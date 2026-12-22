import DeviceActivity
import FamilyControls
import Foundation
import KidGuardCore
import ManagedSettings

/// The part of the Screen Time work that the app and its monitor extension share. It runs with no network.
enum ScreenTimeRules {
    private static let inputFile = "screentime-input", usageFile = "screentime-usage", selectionFile = "screentime-selections"
    /// Usage reaches the parents in steps of a quarter of an hour.
    private static let step = 15
    static var day: DeviceActivityName { DeviceActivityName("day") }
    private static var pause: DeviceActivityName { DeviceActivityName("pause") }
    private static var grant: DeviceActivityName { DeviceActivityName("grant") }
    static var block: DeviceActivityName { DeviceActivityName("block") }

    struct Counted: Codable, Equatable {
        var day: DayKey
        var total = 0
        var byGroup: [String: Int] = [:]
    }

    static var calendar: Calendar { .current }
    static var input: EnforcementInput? { SharedContainer.store.load(EnforcementInput.self, from: inputFile) }

    static var selections: [String: FamilyActivitySelection] {
        get { SharedContainer.store.load([String: FamilyActivitySelection].self, from: selectionFile) ?? [:] }
        set { try? SharedContainer.store.save(newValue, to: selectionFile) }
    }

    static func usage(now: Date = Date()) -> Counted {
        let today = DayKey(now, calendar: calendar)
        let saved = SharedContainer.store.load(Counted.self, from: usageFile)
        return saved?.day == today ? saved! : Counted(day: today)
    }

    static func save(_ usage: Counted) { try? SharedContainer.store.save(usage, to: usageFile) }

    static func status(now: Date = Date()) -> RuleStatus? {
        let counted = usage(now: now)
        return input?.status(used: counted.total, byGroup: counted.byGroup, now: now, calendar: calendar)
    }

    // MARK: Shields

    static func applyShields(now: Date = Date()) {
        guard let input, let status = status(now: now) else { return }
        let settings = ManagedSettingsStore()
        let chosen = selections
        func tokens(_ include: (GroupStatus) -> Bool) -> FamilyActivitySelection {
            status.groups.filter(include).reduce(into: FamilyActivitySelection()) { sum, item in
                guard let selection = chosen[item.id] else { return }
                sum.applicationTokens.formUnion(selection.applicationTokens)
                sum.categoryTokens.formUnion(selection.categoryTokens)
                sum.webDomainTokens.formUnion(selection.webDomainTokens)
            }
        }
        let always = tokens { $0.group.policy == .alwaysAllowed }
        if status.isBlocked {
            shieldApplications([], main: settings)
            settings.shield.applicationCategories = .all(except: always.applicationTokens)
            settings.shield.webDomains = nil
            settings.shield.webDomainCategories = .all(except: always.webDomainTokens)
        } else {
            let blocked = tokens { $0.isBlocked }
            shieldApplications(blocked.applicationTokens.subtracting(always.applicationTokens), main: settings)
            settings.shield.applicationCategories = blocked.categoryTokens.isEmpty ? nil : .specific(blocked.categoryTokens, except: always.applicationTokens)
            settings.shield.webDomains = blocked.webDomainTokens
            settings.shield.webDomainCategories = blocked.categoryTokens.isEmpty ? nil : .specific(blocked.categoryTokens, except: always.webDomainTokens)
        }
        let blockedSites = Set(input.rules.web.blocked.map { WebDomain(domain: $0) })
        if input.rules.web.limitsAdultContent {
            settings.webContent.blockedByFilter = .auto(blockedSites, except: Set(input.rules.web.allowed.map { WebDomain(domain: $0) }))
        } else {
            settings.webContent.blockedByFilter = blockedSites.isEmpty ? nil : .specific(blockedSites)
        }
        settings.application.denyAppRemoval = true
    }

    /// One store shields at most fifty apps, so a long list is spread over a few named ones.
    private static let appsPerStore = 50, extraStores = 7

    private static func shieldApplications(_ tokens: Set<ApplicationToken>, main: ManagedSettingsStore) {
        // Sorted by their encoded form, so an app keeps its store from one call to the next.
        let encoder = JSONEncoder()
        let sorted = tokens.count <= appsPerStore ? Array(tokens)
            : tokens.map { ($0, (try? encoder.encode($0)).map { $0.base64EncodedString() } ?? "") }.sorted { $0.1 < $1.1 }.map(\.0)
        let chunks = stride(from: 0, to: sorted.count, by: appsPerStore).map { Set(sorted[$0..<min($0 + appsPerStore, sorted.count)]) }
        main.shield.applications = chunks.first.flatMap { $0.isEmpty ? nil : $0 }
        for index in 0..<extraStores {
            let chunk = chunks.count > index + 1 ? chunks[index + 1] : nil
            let store = ManagedSettingsStore(named: .init("apps\(index)"))
            if store.shield.applications != chunk { store.shield.applications = chunk }
        }
    }

    static func clear() {
        ManagedSettingsStore().clearAllSettings()
        (0..<extraStores).forEach { ManagedSettingsStore(named: .init("apps\($0)")).clearAllSettings() }
        DeviceActivityCenter().stopMonitoring()
        [inputFile, usageFile, selectionFile].forEach(SharedContainer.store.remove)
    }

    // MARK: Monitoring

    /// Saves the rules and restarts the system's timers, only when something that affects them changed.
    static func install(_ input: EnforcementInput, now: Date = Date()) throws {
        let previous = self.input
        try SharedContainer.store.save(input, to: inputFile)
        applyShields(now: now)
        if previous != input || DeviceActivityCenter().activities.isEmpty { try startMonitoring(now: now) }
    }

    static func startMonitoring(now: Date = Date()) throws {
        guard let input, let status = status(now: now) else { return }
        let center = DeviceActivityCenter()
        let counted = usage(now: now)
        let chosen = selections
        // Before iOS 17.4 a restarted monitor counts from zero, so the thresholds discount what is already known.
        let countsFromStart: Bool = if #available(iOS 17.4, *) { true } else { false }

        var events: [DeviceActivityEvent.Name: DeviceActivityEvent] = [:]
        func watch(_ name: String, minutes: Int, known: Int, selection: FamilyActivitySelection?) {
            let threshold = countsFromStart ? minutes : minutes - known
            guard minutes > known, threshold > 0 else { return }
            let applications = selection?.applicationTokens ?? [], categories = selection?.categoryTokens ?? [], domains = selection?.webDomainTokens ?? []
            let time = DateComponents(hour: threshold / 60, minute: threshold % 60)
            if #available(iOS 17.4, *) {
                events[.init(name)] = DeviceActivityEvent(applications: applications, categories: categories, webDomains: domains, threshold: time, includesPastActivity: true)
            } else {
                events[.init(name)] = DeviceActivityEvent(applications: applications, categories: categories, webDomains: domains, threshold: time)
            }
        }

        // With no selection the system counts every app.
        for minutes in stride(from: step, through: 12 * 60, by: step) { watch("total|\(minutes)", minutes: minutes, known: counted.total, selection: nil) }
        if let allowance = status.allowance {
            // Use on other devices belongs to the day it was counted; right after midnight it is yesterday's.
            let elsewhere = input.day == DayKey(now, calendar: calendar) ? input.usedElsewhere : 0
            let own = allowance - elsewhere
            watch("total|\(own)", minutes: own, known: counted.total, selection: nil)
            for mark in TimeWarning.dayMarks { watch("total|\(own - mark)", minutes: own - mark, known: counted.total, selection: nil) }
        }
        for item in status.groups {
            guard let selection = chosen[item.id], !(selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty && selection.webDomainTokens.isEmpty) else { continue }
            let known = counted.byGroup[item.id] ?? 0
            for minutes in stride(from: step, through: 4 * 60, by: step) { watch("\(item.id)|\(minutes)", minutes: minutes, known: known, selection: selection) }
            if let remaining = item.remaining {
                for left in [0, TimeWarning.groupMark] { watch("\(item.id)|\(known + remaining - left)", minutes: known + remaining - left, known: known, selection: selection) }
            }
        }

        center.stopMonitoring()
        try center.startMonitoring(day, during: DeviceActivitySchedule(
            intervalStart: DateComponents(hour: 0, minute: 0), intervalEnd: DateComponents(hour: 23, minute: 59), repeats: true), events: events)

        // The system follows twenty activities per app: the day, a pause, a grant, a block and up to sixteen schedules.
        for schedule in input.rules.schedules.filter(\.isEnabled).prefix(16) {
            try? center.startMonitoring(DeviceActivityName("schedule|\(schedule.id)"), during: DeviceActivitySchedule(
                intervalStart: DateComponents(hour: schedule.start.hour, minute: schedule.start.minute),
                intervalEnd: DateComponents(hour: schedule.end.hour, minute: schedule.end.minute), repeats: true,
                warningTime: DateComponents(minute: TimeWarning.scheduleMark)))
        }
        if let until = input.rules.pause?.until { watchEnd(until, as: pause, now: now, center: center) }
        // The system allows no more activities, so the block's timer also wakes the device where a schedule
        // was moved just for today: the usual times are watched above, the moved ones are not.
        let moved = RuleEngine(calendar: calendar).changeMoments(input.rules, after: now, warningMinutes: TimeWarning.scheduleMark).first
        if let end = (input.rules.groups.compactMap({ $0.activeBlock(at: now) }) + [moved].compactMap { $0 }).min() { watchEnd(end, as: block, now: now, center: center) }
        if let end = input.grants.filter({ $0.isRunning(at: now) }).map({ $0.createdAt.addingTimeInterval(Double($0.minutes) * 60) }).min() {
            watchEnd(end, as: grant, now: now, center: center)
        }
    }

    /// Wakes the extension at a given moment. The system asks for intervals of at least fifteen minutes, so the start goes back in time.
    private static func watchEnd(_ end: Date, as name: DeviceActivityName, now: Date, center: DeviceActivityCenter) {
        guard end > now else { return }
        let start = min(now, end.addingTimeInterval(-16 * 60))
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        SharedContainer.defaults.set(end.timeIntervalSince1970, forKey: "watchedEnd.\(name.rawValue)")
        try? center.startMonitoring(name, during: DeviceActivitySchedule(
            intervalStart: calendar.dateComponents(parts, from: start), intervalEnd: calendar.dateComponents(parts, from: end), repeats: false))
    }

    // MARK: Called by the extension

    /// A pause, a grant or a block really ran out, rather than being stopped early when the timers were set again.
    /// Only then are the timers set again, for whatever comes next, so a restart cannot set off another one.
    static func endReached(_ activity: DeviceActivityName, now: Date = Date()) -> Bool {
        guard [pause, grant, block].contains(activity) else { return false }
        let end = SharedContainer.defaults.double(forKey: "watchedEnd.\(activity.rawValue)")
        return end > 0 && now.timeIntervalSince1970 >= end - 2
    }

    /// Returns what the child should be told.
    static func thresholdReached(_ event: String, now: Date = Date()) -> [TimeWarning] {
        let parts = event.split(separator: "|").map(String.init)
        guard parts.count == 2, let minutes = Int(parts[1]), let input else { return [] }
        let before = status(now: now)
        var counted = usage(now: now)
        if parts[0] == "total" {
            counted.total = max(counted.total, minutes)
        } else {
            counted.byGroup[parts[0]] = max(counted.byGroup[parts[0]] ?? 0, minutes)
            counted.total = max(counted.total, minutes)
        }
        save(counted)
        applyShields(now: now)
        leaveUsage(counted, input: input, now: now)

        guard let before, let after = status(now: now) else { return [] }
        if after.remaining == 0, before.remaining != 0 { leaveEvent(.limitReached, "", input: input, now: now) }
        for (old, new) in zip(before.groups, after.groups) where new.remaining == 0 && old.remaining != 0 {
            leaveEvent(.groupLimitReached, new.group.name, input: input, now: now)
        }
        return TimeWarning.due(from: before, at: now, to: after, now: now)
    }

    /// A schedule moved just for today, about to start. The usual warning comes at the usual time, so this one
    /// is told when the block's timer wakes the extension a few minutes before the new time.
    static func movedScheduleComing(now: Date = Date()) -> TimeWarning? {
        guard let status = status(now: now), !status.isBlocked, let next = status.next, RuleEngine(calendar: calendar).isMoved(next),
              next.start.timeIntervalSince(now) <= Double(TimeWarning.scheduleMark * 60 + 60) else { return nil }
        return .schedule(next, minutes: TimeWarning.scheduleMark)
    }

    /// The schedule about to start, unless today is not one of its days or the screen is already closed.
    static func scheduleComing(_ activity: DeviceActivityName, now: Date = Date()) -> TimeWarning? {
        guard let status = status(now: now), !status.isBlocked, let next = status.next, activity.rawValue == "schedule|\(next.schedule.id)",
              !RuleEngine(calendar: calendar).isMoved(next),
              next.start.timeIntervalSince(now) <= Double(TimeWarning.scheduleMark * 60 + 60) else { return nil }
        return .schedule(next, minutes: TimeWarning.scheduleMark)
    }

    private static func leaveUsage(_ counted: Counted, input: EnforcementInput, now: Date) {
        let usage = Usage(childID: input.childID, deviceID: input.deviceID, day: counted.day, total: counted.total, byGroup: counted.byGroup, updatedAt: now)
        if let record = try? SyncRecord(usage) { SharedContainer.leave(record) }
    }

    private static func leaveEvent(_ topic: Event.Topic, _ subject: String, input: EnforcementInput, now: Date) {
        if let record = try? SyncRecord(Event(childID: input.childID, topic: topic, subject: subject, date: now)) { SharedContainer.leave(record) }
    }
}
