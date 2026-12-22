import AppKit
import IOKit.pwr_mgt
import KidGuardCore
import ServiceManagement

/// The agent on a child's Mac: counts what is used and covers the screen when time is up.
@MainActor
final class MacEnforcer: Enforcer {
    private struct Counted: Codable {
        var day: DayKey
        var seconds: [String: Double] = [:]
    }

    static let shared = MacEnforcer()
    private static let file = "mac-usage"
    private static let beat: TimeInterval = 3
    /// Away from the keyboard this long, time stops counting.
    private static let idleLimit: TimeInterval = 180

    var onUsage: ((Int, [String: Int]) -> Void)?
    var onEvent: ((Event.Topic, String) -> Void)?
    var onWarning: ((TimeWarning) -> Void)?
    var onProtectionChange: (() -> Void)?

    private(set) var isResting = false
    private(set) var installedApps: [InstalledApp] = []
    private var input: EnforcementInput?
    private var counted: Counted
    private var timer: Timer?
    private var observers: [any NSObjectProtocol] = []
    private var lastStatus: RuleStatus?
    private var lastLook = Date()
    private var lastBeat = Date()
    private var hiddenOnce: Set<pid_t> = []
    private var lastReport = Date.distantPast
    private var lastReported = 0
    private let curtain = BlockCurtain()
    private let store = SharedContainer.store
    private var calendar: Calendar { .current }

    private init() {
        counted = store.load(Counted.self, from: Self.file) ?? Counted(day: DayKey(Date(), calendar: .current))
    }

    var protection: Device.Protection {
        if isResting { return .resting }
        return MacAccount.isAdministrator ? .adminAccount : .active
    }

    func authorize() async throws { try SMAppService.mainApp.register() }

    func apply(_ input: EnforcementInput) {
        self.input = input
        if timer == nil { start() }
        enforce()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        input = nil
        lastStatus = nil
        curtain.lift()
        store.remove(Self.file)
        counted = Counted(day: DayKey(Date(), calendar: calendar))
        try? SMAppService.mainApp.unregister()
    }

    private func start() {
        lastBeat = Date()
        let timer = Timer(timeInterval: Self.beat, repeats: true) { _ in
            MainActor.assumeIsolated { MacEnforcer.shared.tick() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer

        func on(_ name: Notification.Name, _ action: @escaping @MainActor @Sendable () -> Void) {
            observers.append(NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated(action)
            })
        }
        on(NSWorkspace.didActivateApplicationNotification) { MacEnforcer.shared.enforce() }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            on(name) { MacEnforcer.shared.rest(true) }
        }
        on(NSWorkspace.willPowerOffNotification) {
            MacEnforcer.shared.rest(true)
            // A cancelled log out leaves the Mac in use, so protection comes back. Five minutes leave time
            // for another app's question about unsaved work, without the block screen covering it.
            Task {
                try? await Task.sleep(for: .seconds(300))
                MacEnforcer.shared.rest(false)
            }
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            on(name) { MacEnforcer.shared.rest(false) }
        }
        Task { installedApps = await InstalledAppFinder.find() }
    }

    private func rest(_ value: Bool) {
        guard isResting != value else { return }
        isResting = value
        lastBeat = Date()
        onProtectionChange?()
    }

    // MARK: Counting

    private func tick() {
        let now = Date()
        // A long gap means the Mac was asleep or busy, not in use.
        let elapsed = min(now.timeIntervalSince(lastBeat), Self.beat * 2)
        lastBeat = now
        let today = DayKey(now, calendar: calendar)
        if counted.day != today { counted = Counted(day: today) }

        if !isResting, !curtain.isDown, !isIdle, let app = NSWorkspace.shared.frontmostApplication, let id = app.bundleIdentifier,
           id != Bundle.main.bundleIdentifier, id != "com.apple.loginwindow", id != "com.apple.ScreenSaver.Engine" {
            counted.seconds[id, default: 0] += elapsed
        }
        enforce()
        let total = minutes.total
        if total != lastReported, now.timeIntervalSince(lastReport) >= 60 || lastStatus?.isBlocked == true { report(total, at: now) }
    }

    private func report(_ total: Int, at now: Date) {
        lastReported = total
        lastReport = now
        try? store.save(counted, to: Self.file)
        onUsage?(total, minutes.groups)
    }

    private var isIdle: Bool {
        guard let anyInput = CGEventType(rawValue: ~0),
              CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput) > Self.idleLimit else { return false }
        // A film or a video keeps the display awake with no keyboard or mouse: that is use too.
        return !Self.keepsDisplayAwake
    }

    private static var keepsDisplayAwake: Bool {
        var status: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsStatus(&status) == kIOReturnSuccess,
              let values = status?.takeRetainedValue() as? [String: Int] else { return false }
        return (values[kIOPMAssertPreventUserIdleDisplaySleep] ?? 0) > 0
    }

    private var minutes: (total: Int, groups: [String: Int]) {
        let groups = (input?.rules.groups ?? []).reduce(into: [String: Int]()) { sum, group in
            let seconds = group.macApps.reduce(0.0) { $0 + (counted.seconds[$1] ?? 0) }
            if seconds >= 60 { sum[group.id] = Int(seconds / 60) }
        }
        return (Int(counted.seconds.values.reduce(0, +) / 60), groups)
    }

    // MARK: Applying

    private func enforce() {
        guard let input, !isResting else { return }
        let used = minutes
        let now = Date()
        let status = input.status(used: used.total, byGroup: used.groups, now: now, calendar: calendar)
        if let lastStatus { TimeWarning.due(from: lastStatus, at: lastLook, to: status, now: now).forEach { onWarning?($0) } }
        lastLook = now
        announce(from: lastStatus, to: status)
        lastStatus = status

        let front = NSWorkspace.shared.frontmostApplication
        let always = Set(input.rules.groups.filter { $0.policy == .alwaysAllowed }.flatMap(\.macApps))
        if status.isBlocked {
            if let id = front?.bundleIdentifier, always.contains(id) {
                // An app that is always allowed may be used, alone.
                curtain.lift()
                hideOthers(except: always)
            } else {
                curtain.lower(status: status, allowed: always.sorted())
            }
            return
        }
        curtain.lift()
        let blocked = status.groups.filter(\.isBlocked)
        guard !blocked.isEmpty, let front, let id = front.bundleIdentifier, !always.contains(id),
              let group = blocked.first(where: { $0.group.macApps.contains(id) }) else { return }
        // Hiding keeps unsaved work. An app that comes straight back, or refuses to hide, is asked to quit.
        if hiddenOnce.contains(front.processIdentifier) || !front.hide() { front.terminate() }
        hiddenOnce.insert(front.processIdentifier)
        curtain.explain(app: front.localizedName ?? "", group: group)
    }

    private func hideOthers(except allowed: Set<String>) {
        for app in NSWorkspace.shared.runningApplications
        where app.activationPolicy == .regular && !app.isHidden && app != .current && !allowed.contains(app.bundleIdentifier ?? "") {
            app.hide()
        }
    }

    private func announce(from old: RuleStatus?, to new: RuleStatus) {
        guard let old else { return }
        if new.remaining == 0, let before = old.remaining, before > 0 { onEvent?(.limitReached, "") }
        for item in new.groups where item.remaining == 0 {
            if let before = old.groups.first(where: { $0.id == item.id })?.remaining, before > 0 { onEvent?(.groupLimitReached, item.group.name) }
        }
        if new.isBlocked != old.isBlocked { hiddenOnce = [] }
    }
}

enum MacAccount {
    /// Members of the admin group can close or remove anything, so rules cannot hold for them.
    static let isAdministrator: Bool = {
        var count: Int32 = 128
        var groups = [Int32](repeating: 0, count: Int(count))
        guard let user = getpwuid(getuid()), getgrouplist(user.pointee.pw_name, Int32(user.pointee.pw_gid), &groups, &count) >= 0 else { return false }
        return groups.prefix(Int(count)).contains(80)
    }()
}

enum InstalledAppFinder {
    static func find() async -> [InstalledApp] {
        await Task.detached(priority: .utility) {
            let folders = ["/Applications", "/Applications/Utilities", "/System/Applications", NSHomeDirectory() + "/Applications"]
            var seen = Set<String>()
            return folders.flatMap { folder in
                (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil)) ?? []
            }
            .filter { $0.pathExtension == "app" }
            .compactMap { url -> InstalledApp? in
                guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier, seen.insert(id).inserted else { return nil }
                let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
                return InstalledApp(bundleID: id, name: name, icon: icon(of: url))
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        }.value
    }

    private static func icon(of url: URL) -> Data? {
        let side = 32
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
                                            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSWorkspace.shared.icon(forFile: url.path).draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        return bitmap.representation(using: .png, properties: [:])
    }
}
