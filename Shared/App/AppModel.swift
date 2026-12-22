import CloudKit
import KidGuardCore
import SwiftUI
import WidgetKit

/// The state of the app and every action the interface can take.
@MainActor @Observable
final class AppModel {
    enum Stage: Equatable {
        case welcome, parent
        /// An invited device: joining, waiting for a parent to confirm it, or, for a child, fully set up.
        case joining, awaitingParent, childSetup, child
    }

    struct Session: Codable, Equatable {
        var role: Role?
        var childID: String?
        var deviceID = UUID().uuidString
        var setupDone = false
        /// An adult invited by whoever created the family.
        var isGuest: Bool?
    }

    enum Celebration: Equatable { case missionApproved(String, Int), timeGranted(Int), declined(String), reviewed(String) }

    let preferences = Preferences.shared
    private(set) var vault: PINVault
    @ObservationIgnored let calendar: Calendar = {
        var calendar = Calendar.current
        calendar.locale = .current
        return calendar
    }()
    @ObservationIgnored let location = LocationService()

    private(set) var family = FamilyState()
    private(set) var session = Session()
    private(set) var isDemo = false
    private(set) var syncStatus = SyncStatus.idle {
        // A sync in progress says nothing about the network; the last one that finished does.
        didSet { if syncStatus != .syncing { canReachFamily = syncStatus == .idle } }
    }
    /// A parent turned down this device's request to join; the code screen says so.
    var wasRefused = false
    /// Whether what the child sends now can leave the device; otherwise it waits for the network.
    private(set) var canReachFamily = true
    private(set) var lastSync: Date?
    private(set) var celebration: Celebration?
    private(set) var locationAsked: [String: Date] = [:]
    /// Moves every few seconds so that remaining time and "updated ago" stay true on screen.
    private var tick = Date()

    @ObservationIgnored private var demoStart = Date()
    @ObservationIgnored private var demoOpening = Date()
    @ObservationIgnored private var sync: (any SyncService)?
    @ObservationIgnored private(set) var enforcer: any Enforcer = DemoEnforcer()
    @ObservationIgnored private var tracker = GeofenceTracker()
    @ObservationIgnored private var ticker: Task<Void, Never>?
    @ObservationIgnored private var celebrationTask: Task<Void, Never>?
    @ObservationIgnored private let makeEnforcer: @MainActor () -> any Enforcer
    @ObservationIgnored private var warnedDevices: Set<String> = []
    @ObservationIgnored private var lastHeartbeat = Date.distantPast
    @ObservationIgnored private var lastRulesNotice = Date.distantPast
    @ObservationIgnored private var lastSnapshot: WidgetSnapshot?
    @ObservationIgnored private let store = SharedContainer.store

    private enum File { static let family = "family", session = "session", tracker = "geofences" }

    init(makeEnforcer: @escaping @MainActor () -> any Enforcer) {
        self.makeEnforcer = makeEnforcer
        vault = PINVault(isVolatile: LaunchOptions.uiTesting)
        if LaunchOptions.demo {
            enterDemo()
            if let child = LaunchOptions.value("-child") { viewDemo(as: child) }
        } else if !LaunchOptions.uiTesting {
            restore()
        }
        Notifier.shared.onAnswer = { [weak self] id, minutes in await self?.answer(requestID: id, minutes: minutes) }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                self?.pulse()
            }
        }
    }

    // MARK: Questions

    var now: Date {
        _ = tick
        return clock
    }
    private var clock: Date { isDemo ? demoOpening.addingTimeInterval(Date().timeIntervalSince(demoStart)) : Date() }

    var stage: Stage {
        switch session.role {
        case nil: return .welcome
        case .parent:
            guard isGuest, !isTrusted else { return .parent }
            return family.guardians[session.deviceID] == nil ? .joining : .awaitingParent
        case .child:
            guard let id = session.childID, family.children[id] != nil else { return .joining }
            if isDemo { return .child }
            // Once set up, only removing the device ends protection: a stale copy of the family's settings
            // that misses the approval must not switch it off.
            if session.setupDone { return .child }
            return family.family.approvedDevices.contains(session.deviceID) ? .childSetup : .awaitingParent
        }
    }

    var children: [ChildProfile] { family.sortedChildren }
    /// Devices still on an older app, which could drop today's changes or repeating missions when they save.
    var devicesBehind: [String] { isDemo ? [] : family.devicesBehind() }
    /// Another device already has a newer KidGuard than this one.
    var isBehind: Bool { !isDemo && family.isBehind() }
    var currentChild: ChildProfile? { session.childID.flatMap { family.children[$0] } }
    /// Joined a family that somebody else created.
    var isGuest: Bool { session.isGuest == true }
    private var isTrusted: Bool { family.trustedAdults[session.deviceID] != nil }
    /// The invitation was opened and the family arrived.
    var hasFamily: Bool { !family.settings.isEmpty }
    var unconfirmedGuardians: [Guardian] {
        isGuest || session.role != .parent ? [] : family.sortedGuardians.filter { family.trustedAdults[$0.id] == nil }
    }
    var hasPIN: Bool { vault.record != nil }
    /// CloudKit and Family Controls need a build signed with the app's entitlements.
    var canUseRealServices: Bool { SharedContainer.isSigned }

    func status(of child: ChildProfile) -> RuleStatus {
        family.status(of: child.id, now: now, calendar: calendar)
            ?? RuleEngine(calendar: calendar).status(rules: child.rules, used: 0, usedByGroup: [:], grants: [], redeemed: 0, now: now)
    }

    /// Devices that have not said yet that the latest rules are in force there.
    func devicesWaiting(for child: ChildProfile) -> [Device] {
        family.devices(of: child.id).filter { family.family.approvedDevices.contains($0.id) && !$0.applies(child) }
    }

    /// True when every device that could tell where the child is says that it may not.
    func isLocationOff(for childID: String) -> Bool {
        let devices = family.devices(of: childID)
        return !devices.isEmpty && devices.allSatisfy { $0.sharesLocation == false }
    }

    func lastReading(of childID: String) -> Reading? { family.readings(of: childID).last }

    func place(at coordinate: Coordinate) -> Place? {
        family.sortedPlaces.filter { $0.coordinate.distance(to: coordinate) <= $0.radius }
            .min { $0.coordinate.distance(to: coordinate) < $1.coordinate.distance(to: coordinate) }
    }

    func todaysReadings(of childID: String) -> [Reading] {
        let start = calendar.startOfDay(for: now)
        return family.readings(of: childID).filter { $0.date >= start }
    }

    func state(of request: TimeRequest) -> RequestState { RequestState.of(request, answer: family.answers[request.id], now: now) }

    var pendingRequests: [TimeRequest] { family.pendingRequests(now: now) }

    var waitingMissions: [Mission] { children.flatMap { family.missions(of: $0.id) }.filter { family.state(of: $0) == .waiting } }

    // MARK: Sessions

    private func restore() {
        session = store.load(Session.self, from: File.session) ?? Session()
        family = store.load(FamilyState.self, from: File.family) ?? FamilyState()
        family.setPINDigest(vault.record)
        tracker = store.load(GeofenceTracker.self, from: File.tracker) ?? GeofenceTracker()
        guard let role = session.role, canUseRealServices else { return }
        connect(as: role)
        if stage == .child { startChildServices() }
    }

    private func connect(as role: Role) {
        let service = CloudKitSyncService(role: role, isGuest: isGuest, store: store)
        sync = service
        service.onEvent = { [weak self] in self?.handle($0) }
        service.copy = { [weak self] kind, id in self?.family.record(kind, id: id) }
        Task { await service.start() }
    }

    func becomeParent(pin: String) async {
        let record = await Task.detached { PINRecord(secret: pin) }.value
        session.role = .parent
        session.isGuest = nil
        connect(as: .parent)
        updateFamily { $0.pin = record }
        saveSession()
    }

    func enterDemo() {
        leaveRealServices()
        isDemo = true
        demoStart = Date()
        demoOpening = DemoFamily.openingMoment(demoStart, calendar: calendar)
        family = DemoFamily.make(now: demoOpening, calendar: calendar, language: preferences.language)
        vault = PINVault(isVolatile: true)
        vault.record = family.family.pin
        session = Session(role: .parent)
        lastSync = demoOpening
        syncStatus = .idle
        enforcer = DemoEnforcer()
        let service = DemoSyncService(calendar: calendar) { [weak self] in self?.clock ?? Date() }
        service.onEvent = { [weak self] in self?.handle($0) }
        service.devices = { [weak self] in self?.family.devices(of: $0) ?? [] }
        sync = service
        Task { await service.start() }
        tick = Date()
    }

    /// Nil shows the parent's side.
    func viewDemo(as childID: String?) {
        guard isDemo else { return }
        session.role = childID == nil ? .parent : .child
        session.childID = childID
        (sync as? DemoSyncService)?.viewer = childID == nil ? .parent : .child
        celebration = nil
    }

    func leaveDemo() {
        sync?.stop()
        sync = nil
        isDemo = false
        vault = PINVault(isVolatile: LaunchOptions.uiTesting)
        session = Session()
        family = FamilyState()
        lastSync = nil
        lastSnapshot = nil
        if !LaunchOptions.uiTesting, !LaunchOptions.demo { restore() }
    }

    private func leaveRealServices() {
        sync?.stop()
        sync = nil
        location.stop()
    }

    func languageChanged() {
        Notifier.shared.registerActions()
        if isDemo { receive(DemoFamily.translated(family, to: preferences.language, now: clock)) }
        lastSnapshot = nil
        writeSnapshot()
    }

    /// Forgets everything on this device and goes back to the first screen.
    func resetDevice(eraseCloud: Bool) async throws {
        if let cloud = sync as? CloudKitSyncService {
            if eraseCloud {
                try await cloud.eraseEverything()
            } else {
                if session.role == .child { remove([(.device, session.deviceID), (.appList, session.deviceID)]) ; await cloud.refresh(); await cloud.leave() }
                if isGuest { remove([(.guardian, session.deviceID)]); await cloud.refresh(); await cloud.leave() }
                cloud.forget()
            }
        }
        enforcer.stop()
        location.stop()
        sync = nil
        vault.erase()
        [File.family, File.session, File.tracker, WidgetSnapshot.file].forEach(store.remove)
        session = Session()
        family = FamilyState()
        lastSync = nil
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Changes

    private func commit<T: Syncable>(_ values: [T]) {
        let records = values.compactMap { value -> SyncRecord? in
            var value = value
            // Two changes in the same instant must still be ordered.
            value.updatedAt = max(clock, value.updatedAt)
            return try? SyncRecord(value)
        }
        let accepted = records.filter { family.apply($0) }
        sync?.send(accepted)
        changed()
    }

    private func commit<T: Syncable>(_ value: T) { commit([value]) }

    private func remove(_ items: [(RecordKind, String)]) {
        guard !items.isEmpty else { return }
        let records = items.map { SyncRecord.deletion(of: $0.0, id: $0.1, at: .distantFuture) }
        records.forEach { family.apply($0) }
        sync?.send(records)
        changed()
    }

    private func changed() {
        if !isDemo {
            var copy = family
            if session.role == .child { vault.record = family.family.pin }
            copy.setPINDigest(nil)
            try? store.save(copy, to: File.family)
        }
        if stage == .child || stage == .childSetup { applyRules() }
        writeSnapshot()
    }

    private func saveSession() { if !isDemo { try? store.save(session, to: File.session) } }

    func update(_ child: ChildProfile, _ edit: (inout ChildProfile) -> Void) {
        guard let stored = family.children[child.id] else { return }
        var current = stored
        edit(&current)
        guard current != stored else { return }
        commit(stamped(current, after: stored.updatedAt))
    }

    /// Stamped now, or just after the copy it replaces when that one carries a later time (another device's clock
    /// running ahead), so the change is never taken for an older one and dropped.
    private func stamped<T: Syncable>(_ value: T, after previous: Date? = nil) -> T {
        var value = value
        value.updatedAt = max(clock, (previous ?? .distantPast).addingTimeInterval(0.001))
        return value
    }

    func updateFamily(_ edit: (inout FamilySettings) -> Void) {
        var settings = family.family
        edit(&settings)
        if settings.pin != family.family.pin { vault.record = settings.pin }
        commit(stamped(settings, after: family.family.updatedAt))
    }

    func addChild(name: String, age: Int, style: ChildProfile.Style, tint: Tint) -> ChildProfile {
        let rules = RuleSet(
            dailyLimits: Dictionary(uniqueKeysWithValues: Weekday.allCases.map { ($0, style == .child ? 90 : 150) }),
            schedules: [Schedule(kind: .bedtime, days: Set(Weekday.allCases), start: style == .child ? TimeOfDay(21, 30) : TimeOfDay(23), end: TimeOfDay(7, 30))],
            groups: [
                AppGroup(name: t("group.games"), symbol: "gamecontroller.fill", tint: .orange),
                AppGroup(name: t("group.social"), symbol: "bubble.left.and.bubble.right.fill", tint: .blue),
                AppGroup(name: t("group.study"), symbol: "book.fill", tint: .green, policy: .alwaysAllowed)
            ])
        let child = ChildProfile(name: name, age: age, style: style, tint: tint, rules: rules, updatedAt: clock)
        commit(child)
        return child
    }

    func removeChild(_ child: ChildProfile) {
        let devices = family.devices(of: child.id).map(\.id)
        endAccess(of: devices)
        remove(family.records(ofChild: child.id))
        if !devices.isEmpty { updateFamily { $0.approvedDevices.subtract(devices) } }
    }

    func pause(_ child: ChildProfile, minutes: Int?) {
        Feedback.play(.lock)
        update(child) { $0.rules.pause = Pause(since: self.clock, until: minutes.map { self.clock.addingTimeInterval(Double($0) * 60) }) }
    }

    func resume(_ child: ChildProfile) {
        Feedback.play(.success)
        update(child) { $0.rules.pause = nil }
    }

    func give(_ minutes: Int, to childID: String, group: String? = nil, id: String = UUID().uuidString) {
        commit(Grant(id: id, childID: childID, day: DayKey(clock, calendar: calendar), minutes: minutes, groupID: group, createdAt: clock))
    }

    func answer(_ request: TimeRequest, minutes: Int?, message: String = "") {
        guard state(of: request) == .pending else { return }
        Feedback.play(minutes == nil ? .tap : .success)
        commit(Answer(requestID: request.id, approvedMinutes: minutes, message: message, updatedAt: clock))
        // Sharing the request's identifier, two parents who approve at once still give the time only once.
        if let minutes { give(minutes, to: request.childID, group: request.groupID, id: request.id) }
    }

    /// An answer given from the alert, perhaps with the app in the background: it is sent before the system suspends it again.
    /// Sends what is waiting now. Siri and the Shortcuts app may wake the app only for a moment.
    func flush() async { await sync?.refresh() }

    func answer(requestID: String, minutes: Int?) async {
        guard stage == .parent, let request = family.requests[requestID] else { return }
        answer(request, minutes: minutes)
        await sync?.refresh()
    }

    func block(_ group: AppGroup, of child: ChildProfile, until date: Date?) {
        Feedback.play(date == nil ? .success : .lock)
        update(child) { item in
            guard let index = item.rules.groups.firstIndex(where: { $0.id == group.id }) else { return }
            let isRunning = item.rules.groups[index].activeBlock(at: clock) != nil
            item.rules.groups[index].blockedUntil = date
            if !isRunning { item.rules.groups[index].blockedSince = date == nil ? nil : clock }
        }
    }

    func save(_ place: Place) { commit(stamped(place)) }
    func delete(_ place: Place) { remove([(.place, place.id)]) }

    func save(_ mission: Mission) { commit(stamped(mission)) }
    func delete(_ mission: Mission) { remove([(.mission, mission.id)] + (family.reports[mission.id] == nil ? [] : [(.missionReport, mission.id)])) }

    func addMission(childID: String, title: String, symbol: String, minutes: Int, repeats: Set<Weekday> = []) {
        // A school-days mission made on a Saturday waits for Monday.
        let first = repeats.isEmpty ? nil : MissionBoard.firstDay(of: repeats, from: clock, calendar: calendar).map { max($0, clock) }
        commit(Mission(childID: childID, title: title, symbol: symbol, minutes: minutes, createdAt: clock, repeats: repeats, availableFrom: first))
    }

    func decide(_ mission: Mission, approve: Bool) {
        var decided = mission
        decided.verdict = approve ? .approved : .returned
        decided.decidedAt = clock
        commit(stamped(decided))
        // A repeating mission comes back for its next day. Its identifier names the day, so a second parent
        // approving at the same time makes the very same copy instead of another.
        // It keeps its own date instead of now, so it never wins over the copy another parent already approved.
        if approve, let next = MissionBoard.next(after: mission, now: clock, calendar: calendar), family.missions[next.id] == nil {
            if let record = try? SyncRecord(next), family.apply(record) { sync?.send([record]); changed() }
        }
        if approve { celebrate(.missionApproved(mission.title, mission.minutes)) }
    }

    func askLocation(of childID: String) {
        Feedback.play(.tap)
        locationAsked[childID] = clock
        commit(LocationAsk(childID: childID, updatedAt: clock))
    }

    func isLocating(_ childID: String) -> Bool {
        guard let asked = locationAsked[childID], now.timeIntervalSince(asked) < 60 else { return false }
        return (lastReading(of: childID)?.date ?? .distantPast) < asked
    }

    func eraseLocationHistory() {
        let moment = clock
        updateFamily { $0.historyErasedAt = moment }
        prune()
    }

    func setRetention(_ retention: Retention) {
        updateFamily { $0.retention = retention }
        prune()
    }

    private func prune() {
        guard session.role != nil else { return }
        // In the demo nothing is really stored, but the button must do what it says.
        remove(family.expired(now: clock, calendar: calendar))
    }

    // MARK: Pairing

    func invitation(code: String) async throws -> URL {
        guard let cloud = sync as? CloudKitSyncService else { throw CKError(.notAuthenticated) }
        let digest = await Task.detached { PINRecord(secret: code) }.value
        updateFamily { $0.pairingCode = digest }
        return try await cloud.makeInvitation(title: "KidGuard")
    }

    func confirm(_ device: Device) {
        (sync as? CloudKitSyncService)?.willKeep(.device, device.id)
        updateFamily {
            $0.approvedDevices.insert(device.id)
            $0.pairingCode = nil
        }
        Feedback.play(.success)
    }

    private func endAccess(of devices: [String]) {
        (sync as? CloudKitSyncService)?.willRemove(.device, devices)
    }

    /// Returns false when iCloud does not vouch for this adult, for instance because a child's device uses the same account.
    func confirm(_ guardian: Guardian) -> Bool {
        guard !isGuest, let cloud = sync as? CloudKitSyncService, let account = cloud.account(ofGuardian: guardian.id) else { return false }
        cloud.willKeep(.guardian, guardian.id)
        var accounts = family.trustedAdults
        accounts[guardian.id] = account
        commit(FamilyTrust(accounts: accounts, updatedAt: clock))
        updateFamily { $0.pairingCode = nil }
        Feedback.play(.success)
        return true
    }

    func remove(_ guardian: Guardian) {
        guard !isGuest else { return }
        (sync as? CloudKitSyncService)?.willRemove(.guardian, [guardian.id])
        var accounts = family.trustedAdults
        accounts[guardian.id] = nil
        commit(FamilyTrust(accounts: accounts, updatedAt: clock))
        remove([(.guardian, guardian.id)])
        // Devices ignore what this account wrote from now on, so the rules it left are signed again by the owner.
        if let rules = try? family.rules() { sync?.send(rules) }
    }

    func unpair(_ device: Device) {
        endAccess(of: [device.id])
        remove([(.device, device.id)] + (family.appLists[device.id] == nil ? [] : [(.appList, device.id)]))
        updateFamily { $0.approvedDevices.remove(device.id) }
    }

    func join(_ link: URL) async throws {
        let service = beginJoining()
        try await service.accept(link)
    }

    func join(_ metadata: CKShare.Metadata) {
        guard canUseRealServices, !isDemo, session.role != .parent || isGuest, stage != .child, stage != .parent else { return }
        let service = beginJoining()
        Task {
            do { try await service.accept(metadata) } catch { syncStatus = .failed(error.localizedDescription) }
        }
    }

    private func beginJoining() -> CloudKitSyncService {
        sync?.stop()
        let role: Role = isGuest ? .parent : .child
        let service = CloudKitSyncService(role: role, isGuest: isGuest, store: store)
        service.onEvent = { [weak self] in self?.handle($0) }
        sync = service
        session.role = role
        saveSession()
        return service
    }

    func cancelJoining() {
        wasRefused = false
        (sync as? CloudKitSyncService)?.forget()
        sync = nil
        session = Session()
        family = FamilyState()
        saveSession()
    }

    func startJoining(asGuardian: Bool = false) {
        session.role = asGuardian ? .parent : .child
        session.isGuest = asGuardian ? true : nil
        saveSession()
    }

    /// The same check for an adult, who then waits for the family's creator.
    func identify(asGuardian name: String, code: String) async -> Bool {
        guard let expected = family.family.pairingCode,
              await Task.detached(operation: { expected.matches(code) }).value else { return false }
        commit(Guardian(id: session.deviceID, name: name, updatedAt: clock))
        return true
    }

    /// Checks the code on the parent's screen and presents this device to the family.
    func identify(as childID: String, code: String, deviceName: String) async -> Bool {
        guard let expected = family.family.pairingCode,
              await Task.detached(operation: { expected.matches(code) }).value else { return false }
        session.childID = childID
        saveSession()
        commit(Device(id: session.deviceID, childID: childID, name: deviceName, model: DeviceInfo.model, battery: DeviceInfo.battery,
                      protection: .needsPermission, pairedAt: clock, updatedAt: clock))
        return true
    }

    func finishChildSetup() {
        session.setupDone = true
        saveSession()
        startChildServices()
        log(.paired, DeviceInfo.name)
    }

    // MARK: The child's device

    func prepareEnforcer() {
        guard !isDemo, enforcer is DemoEnforcer else { return }
        let enforcer = makeEnforcer()
        self.enforcer = enforcer
        enforcer.onUsage = { [weak self] total, groups in self?.recordUsage(total, groups) }
        enforcer.onEvent = { [weak self] topic, subject in self?.log(topic, subject) }
        enforcer.onWarning = { Notifier.shared.post(id: "time-warning", title: "KidGuard", body: WarningText.describe($0, Strings(Preferences.shared.language))) }
        enforcer.onProtectionChange = { [weak self] in self?.heartbeat(force: true) }
    }

    private func startChildServices() {
        prepareEnforcer()
        location.onReading = { [weak self] in self?.record($0, accuracy: $1, at: $2) }
        location.onAuthorizationChange = { [weak self] in
            guard let self else { return }
            self.location.start(places: self.family.sortedPlaces)
            self.heartbeat(force: true)
        }
        location.start(places: family.sortedPlaces)
        applyRules()
        collectFromExtensions()
        heartbeat(force: true)
    }

    private func applyRules() {
        guard !isDemo, let child = currentChild, family.family.approvedDevices.contains(session.deviceID) else { return }
        enforcer.apply(EnforcementInput(child: child, deviceID: session.deviceID, state: family, now: clock, calendar: calendar))
        location.start(places: family.sortedPlaces)
    }

    private func recordUsage(_ total: Int, _ groups: [String: Int]) {
        guard let childID = session.childID else { return }
        let usage = Usage(childID: childID, deviceID: session.deviceID, day: DayKey(clock, calendar: calendar), total: total, byGroup: groups, updatedAt: clock)
        if let known = family.usage[usage.id], known.total == total, known.byGroup == groups { return }
        commit(usage)
    }

    private func record(_ point: Coordinate, accuracy: Double, at date: Date) {
        guard let childID = session.childID, stage == .child else { return }
        // Visits can arrive late; anything from before the last reading only fills in the route.
        let isLatest = date >= (lastReading(of: childID)?.date ?? .distantPast)
        var reading = Reading(childID: childID, coordinate: point, accuracy: accuracy, date: date)
        reading.updatedAt = date
        if let record = try? SyncRecord(reading), family.apply(record) { sync?.send([record]) }
        if isLatest {
            for crossing in tracker.update(coordinate: point, accuracy: accuracy, places: family.sortedPlaces) {
                guard let place = family.places[crossing.placeID] else { continue }
                log(crossing.entered ? .arrived : .left, place.name, at: point)
            }
            try? store.save(tracker, to: File.tracker)
        }
        prune()
        changed()
        heartbeat(force: false)
    }

    private func log(_ topic: Event.Topic, _ subject: String = "", at point: Coordinate? = nil) {
        guard let childID = session.childID else { return }
        commit(Event(childID: childID, topic: topic, subject: subject, coordinate: point, date: clock))
    }

    /// Tells the parents this device is still protected.
    private func heartbeat(force: Bool) {
        guard !isDemo, stage == .child, var device = family.devices[session.deviceID] else { return }
        // Parents wait for this to know that a change arrived.
        let applied = enforcer.protection == .needsPermission || !family.family.approvedDevices.contains(device.id) ? nil : currentChild?.updatedAt
        guard force || applied != device.rulesVersion || device.format != DataFormat.current
                || Date().timeIntervalSince(lastHeartbeat) >= ProtectionMonitor.heartbeat else { return }
        lastHeartbeat = Date()
        device.battery = DeviceInfo.battery
        device.protection = enforcer.protection
        device.rulesVersion = applied
        device.sharesLocation = location.isSharing
        device.format = DataFormat.current
        commit(stamped(device))
        let apps = enforcer.installedApps
        if !apps.isEmpty, family.appLists[device.id]?.apps != apps {
            commit(AppList(deviceID: device.id, childID: device.childID, apps: apps, updatedAt: clock))
        }
    }

    /// Screen Time extensions cannot reach iCloud, so they leave notes for the app to pick up.
    func collectFromExtensions() {
        guard !isDemo, stage == .child else { return }
        let records = SharedContainer.collect().filter { family.apply($0) }
        guard !records.isEmpty else { return }
        sync?.send(records)
        changed()
    }

    func requestReview(_ reason: String) {
        guard let childID = session.childID else { return }
        Feedback.play(.success)
        commit(TimeRequest(childID: childID, asksReview: true, reason: reason, createdAt: clock))
    }

    func requestTime(group: String?, minutes: Int? = nil, reason: String) {
        guard let childID = session.childID else { return }
        // Asking again replaces what is still waiting, so parents never get a pile of equal requests.
        remove(family.requests(of: childID).filter { $0.groupID == group && $0.asksReview != true && state(of: $0) == .pending }.map { (.request, $0.id) })
        Feedback.play(.success)
        commit(TimeRequest(childID: childID, groupID: group, minutes: minutes, reason: reason, createdAt: clock))
    }

    func cancel(_ request: TimeRequest) { remove([(.request, request.id)]) }

    func report(_ mission: Mission) {
        Feedback.play(.success)
        commit(MissionReport(missionID: mission.id, updatedAt: clock))
        log(.missionDone, mission.title)
        (sync as? DemoSyncService)?.approveSoon(mission)
    }

    func redeem(_ minutes: Int) {
        guard let childID = session.childID, minutes > 0, minutes <= family.balance(of: childID) else { return }
        commit(Redemption(childID: childID, day: DayKey(clock, calendar: calendar), minutes: minutes, updatedAt: clock))
        celebrate(.timeGranted(minutes))
    }

    func checkIn() {
        Feedback.play(.success)
        shareMoment(.checkIn)
    }

    func sendSOS() {
        Feedback.play(.warning)
        shareMoment(.sos)
    }

    private func shareMoment(_ topic: Event.Topic) {
        let point = session.childID.flatMap { lastReading(of: $0)?.coordinate }
        log(topic, point.flatMap { place(at: $0)?.name } ?? "", at: point)
        // The alert goes out at once with the last known position; a precise one follows.
        if !isDemo { location.requestPreciseReading() }
        Task { await sync?.refresh() }
    }

    // MARK: Arriving changes

    func refresh() async {
        collectFromExtensions()
        await sync?.refresh()
        tick = Date()
    }

    private func handle(_ event: SyncEvent) {
        switch event {
        case .received(let records): receive(records)
        case .status(let status): syncStatus = status
        case .finished(let date):
            lastSync = date
            syncStatus = .idle
        }
    }

    private func receive(_ records: [SyncRecord]) {
        let isFirstSync = !isDemo && family.children.isEmpty
        var fresh: [SyncRecord] = []
        let rulesBefore = session.role == .child ? currentChild?.rules : nil
        withAnimation(Theme.Motion.smooth) {
            fresh = records.filter { family.apply($0) }
        }
        guard !fresh.isEmpty else { return }
        for record in fresh where !isFirstSync {
            guard let payload = record.payload else { continue }
            if stage == .parent { tellParent(record.kind, payload) } else if session.role == .child { tellChild(record.kind, payload) }
        }
        if session.role == .parent, fresh.contains(where: { $0.kind == .familySettings }) { vault.record = family.family.pin }
        if !isGuest, session.role == .parent, !isDemo {
            // An adult who left by themselves is no longer trusted either.
            for record in fresh where record.kind == .guardian && record.payload == nil && family.trustedAdults[record.id] != nil {
                remove(Guardian(id: record.id, name: "", updatedAt: clock))
            }
        }
        if isGuest, !isDemo, isTrusted != session.setupDone {
            // Before the first confirmation there is nothing to lose.
            guard isTrusted else {
                // The family's creator removed this adult.
                Task {
                    await (sync as? CloudKitSyncService)?.leave()
                    try? await resetDevice(eraseCloud: false)
                }
                return
            }
            session.setupDone = true
            saveSession()
            Task { _ = await Notifier.shared.requestAuthorization() }
        }
        // A parent refused this device before it was set up: back to the code, with a word about why.
        if session.role == .child, !isDemo, !session.setupDone, session.childID != nil, family.devices[session.deviceID] == nil,
           fresh.contains(where: { $0.kind == .device && $0.id == session.deviceID && $0.payload == nil }) {
            // The invitation may no longer let it in, so it starts again from a new one, as after Cancel.
            // Later, so the sync service is not taken apart in the middle of its own delivery.
            Task {
                cancelJoining()
                startJoining()
                wasRefused = true
            }
            return
        }
        // A parent removed this device, or the whole child. Both take the device's own record away; an approval
        // missing from an older copy of the settings does not.
        if session.role == .child, !isDemo, session.setupDone, family.devices[session.deviceID] == nil || currentChild == nil {
            enforcer.stop()
            Task {
                await (sync as? CloudKitSyncService)?.leave()
                try? await resetDevice(eraseCloud: false)
            }
            return
        }
        changed()
        if stage == .parent { prune() }
        if stage == .child, !isDemo {
            if let rulesBefore, let rules = currentChild?.rules, rules != rulesBefore { tellAboutRules() }
            heartbeat(force: false)
        }
    }

    /// The child hears that something changed. A parent trying values does not set off one alert per tap.
    private func tellAboutRules() {
        guard clock.timeIntervalSince(lastRulesNotice) > 600 else { return }
        lastRulesNotice = clock
        notifyChild("rules", t("notify.rules"))
    }

    private func decode<T: Syncable>(_ type: T.Type, _ data: Data) -> T? { try? JSONDecoder().decode(type, from: data) }

    private func tellParent(_ kind: RecordKind, _ payload: Data) {
        guard !isDemo else { return }
        func name(_ id: String) -> String { family.children[id]?.name ?? "" }
        let recent = clock.addingTimeInterval(-3600)
        switch kind {
        case .request:
            guard preferences.allows(.requests), let item = decode(TimeRequest.self, payload), item.createdAt > recent else { return }
            if item.asksReview == true {
                Notifier.shared.post(id: item.id, title: t("notify.review", name(item.childID)), body: item.reason, opens: .requests, child: item.childID)
                return
            }
            let group = item.groupID.flatMap { id in family.children[item.childID]?.rules.groups.first { $0.id == id }?.name }
            Notifier.shared.post(id: item.id, title: group.map { t("notify.request.group", name(item.childID), $0) } ?? t("notify.request.time", name(item.childID)), body: item.reason, opens: .requests, child: item.childID,
                                 answers: item.id)
        case .event:
            guard let item = decode(Event.self, payload), item.date > recent, allows(item) else { return }
            Notifier.shared.post(id: item.id, title: name(item.childID), body: EventText.describe(item), isUrgent: item.topic == .sos, opens: screen(for: item.topic), child: item.childID)
        default: break
        }
    }

    /// The screen a parent wants after tapping the alert about an event.
    private func screen(for topic: Event.Topic) -> Destination {
        switch topic {
        case .sos, .checkIn, .arrived, .left: .map
        case .missionDone: .missions
        case .limitReached, .groupLimitReached, .scheduleStarted, .paired: .activity
        case .protectionStopped: .home
        }
    }

    private func allows(_ event: Event) -> Bool {
        switch event.topic {
        case .sos: return true
        case .checkIn: return preferences.allows(.places)
        case .arrived, .left:
            // The place may have been renamed or removed since; then its own switches no longer apply.
            let place = family.places.values.first { $0.name == event.subject }
            return preferences.allows(.places) && (event.topic == .arrived ? place?.notifiesArrival : place?.notifiesDeparture) ?? true
        case .missionDone: return preferences.allows(.missions)
        case .limitReached, .groupLimitReached, .scheduleStarted: return preferences.allows(.limits)
        case .protectionStopped, .paired: return preferences.allows(.protection)
        }
    }

    private func tellChild(_ kind: RecordKind, _ payload: Data) {
        guard let childID = session.childID else { return }
        switch kind {
        case .answer:
            guard let answer = decode(Answer.self, payload), let request = family.requests[answer.id], request.childID == childID else { return }
            if request.asksReview == true {
                celebrate(.reviewed(answer.message))
                notifyChild(answer.id, answer.message.isEmpty ? t("review.replied") : answer.message)
                return
            }
            if let minutes = answer.approvedMinutes {
                celebrate(.timeGranted(minutes))
                notifyChild(answer.id, t("notify.approved", minutes))
            } else {
                celebrate(.declined(answer.message))
                notifyChild(answer.id, answer.message.isEmpty ? t("notify.declined") : answer.message)
            }
        case .mission:
            guard let mission = decode(Mission.self, payload), mission.childID == childID else { return }
            if mission.verdict == .approved, mission.decidedAt.map({ clock.timeIntervalSince($0) < 3600 }) ?? false {
                celebrate(.missionApproved(mission.title, mission.minutes))
                notifyChild(mission.id, t("notify.mission", mission.title, mission.minutes))
            }
        case .locationAsk:
            guard !isDemo, let ask = decode(LocationAsk.self, payload), ask.id == childID, clock.timeIntervalSince(ask.updatedAt) < 600 else { return }
            location.requestPreciseReading()
        default: break
        }
    }

    private func notifyChild(_ id: String, _ text: String) {
        guard !isDemo else { return }
        Notifier.shared.post(id: id, title: "KidGuard", body: text)
    }

    private func celebrate(_ value: Celebration) {
        celebrationTask?.cancel()
        if case .declined = value { Feedback.play(.warning) } else { Feedback.play(.celebrate) }
        withAnimation(Theme.Motion.spring) { celebration = value }
        celebrationTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            withAnimation(Theme.Motion.smooth) { self?.celebration = nil }
        }
    }

    func dismissCelebration() {
        celebrationTask?.cancel()
        withAnimation(Theme.Motion.quick) { celebration = nil }
    }

    // MARK: Time passing

    private func pulse() {
        tick = Date()
        guard !isDemo else { return }
        if stage == .child {
            applyRules()
            heartbeat(force: false)
        } else if stage == .parent {
            watchProtection()
            // An adult who joined with an older version says once that this device now reads the newer data.
            if var guardian = family.guardians[session.deviceID], guardian.format != DataFormat.current {
                guardian.format = DataFormat.current
                commit(stamped(guardian))
            }
        }
        writeSnapshot()
    }

    /// A device that went silent cannot report it itself, so the parent's side notices.
    private func watchProtection() {
        for device in family.devices.values where family.family.approvedDevices.contains(device.id) {
            if ProtectionMonitor.state(of: device, now: clock) == .interrupted {
                guard warnedDevices.insert(device.id).inserted, preferences.allows(.protection) else { continue }
                Notifier.shared.post(id: "protection-\(device.id)", title: t("notify.protection.title"), body: t("notify.protection.body", device.name), opens: .home, child: device.childID)
            } else {
                warnedDevices.remove(device.id)
            }
        }
    }

    private func writeSnapshot() {
        // Sample data never reaches the Home Screen, where nothing would mark it as such.
        guard !isDemo, SharedContainer.isSigned else { return }
        let shown = session.role == .child ? currentChild.map { [$0] } ?? [] : children
        let items = shown.map { child -> WidgetSnapshot.Child in
            let status = status(of: child)
            return .init(id: child.id, name: child.name, tint: child.tint, remaining: status.remaining, progress: status.progress, isBlocked: status.isBlocked)
        }
        let pending = session.role == .child ? nil : pendingRequests.count
        // Rewritten now and then even when nothing changed, so the widgets can tell current from old.
        if let lastSnapshot, items == lastSnapshot.children, pending == lastSnapshot.pending,
           clock.timeIntervalSince(lastSnapshot.updatedAt) < 15 * 60 { return }
        let snapshot = WidgetSnapshot(children: items, updatedAt: clock, pending: pending)
        lastSnapshot = snapshot
        try? store.save(snapshot, to: WidgetSnapshot.file)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
