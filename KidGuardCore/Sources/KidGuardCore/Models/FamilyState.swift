import Foundation

public struct FamilyState: Codable, Hashable, Sendable {
    public private(set) var children: [String: ChildProfile] = [:]
    public private(set) var places: [String: Place] = [:]
    public private(set) var missions: [String: Mission] = [:]
    public private(set) var grants: [String: Grant] = [:]
    public private(set) var answers: [String: Answer] = [:]
    public private(set) var locationAsks: [String: LocationAsk] = [:]
    public private(set) var settings: [String: FamilySettings] = [:]
    public private(set) var devices: [String: Device] = [:]
    public private(set) var appLists: [String: AppList] = [:]
    public private(set) var usage: [String: Usage] = [:]
    public private(set) var reports: [String: MissionReport] = [:]
    public private(set) var redemptions: [String: Redemption] = [:]
    public private(set) var requests: [String: TimeRequest] = [:]
    public private(set) var readings: [String: Reading] = [:]
    public private(set) var events: [String: Event] = [:]
    public private(set) var guardians: [String: Guardian] = [:]
    public private(set) var trusts: [String: FamilyTrust] = [:]

    public init() {}

    /// A family saved by an earlier version lacks the newer collections and must still open.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys) throws -> [String: T] { try values.decodeIfPresent([String: T].self, forKey: key) ?? [:] }
        children = try read(.children)
        places = try read(.places)
        missions = try read(.missions)
        grants = try read(.grants)
        answers = try read(.answers)
        locationAsks = try read(.locationAsks)
        settings = try read(.settings)
        devices = try read(.devices)
        appLists = try read(.appLists)
        usage = try read(.usage)
        reports = try read(.reports)
        redemptions = try read(.redemptions)
        requests = try read(.requests)
        readings = try read(.readings)
        events = try read(.events)
        guardians = try read(.guardians)
        trusts = try read(.trusts)
    }

    // MARK: Changes

    /// Stores a value unless something newer is already there. Returns whether anything changed.
    @discardableResult
    public mutating func apply(_ record: SyncRecord) -> Bool {
        switch record.kind {
        case .child: merge(record, into: \.children)
        case .place: merge(record, into: \.places)
        case .mission: merge(record, into: \.missions)
        case .grant: merge(record, into: \.grants)
        case .answer: merge(record, into: \.answers)
        case .locationAsk: merge(record, into: \.locationAsks)
        case .familySettings: merge(record, into: \.settings)
        case .device: merge(record, into: \.devices)
        case .appList: merge(record, into: \.appLists)
        case .usage: merge(record, into: \.usage)
        case .missionReport: merge(record, into: \.reports)
        case .redemption: merge(record, into: \.redemptions)
        case .request: merge(record, into: \.requests)
        case .reading: merge(record, into: \.readings)
        case .event: merge(record, into: \.events)
        case .guardian: merge(record, into: \.guardians)
        case .trust: merge(record, into: \.trusts)
        }
    }

    private mutating func merge<T: Syncable>(_ record: SyncRecord, into path: WritableKeyPath<FamilyState, [String: T]>) -> Bool {
        let current = self[keyPath: path][record.id]
        guard let payload = record.payload else {
            guard let current, current.updatedAt <= record.updatedAt else { return false }
            self[keyPath: path][record.id] = nil
            return true
        }
        guard let value = try? JSONDecoder().decode(T.self, from: payload), value.id == record.id,
              current.map({ $0.updatedAt < value.updatedAt }) ?? true else { return false }
        self[keyPath: path][record.id] = value
        return true
    }

    /// Records to delete so that the history respects the retention the family chose, and so old data does not pile up.
    public func expired(now: Date, calendar: Calendar) -> [(RecordKind, String)] {
        let kept = Set(LocationHistory.prune(Array(readings.values), retention: family.retention,
                                             erasedAt: family.historyErasedAt, now: now).map(\.id))
        let month = now.addingTimeInterval(-30 * 86_400)
        let oldest = DayKey(month, calendar: calendar)
        var gone = readings.keys.filter { !kept.contains($0) }.map { (RecordKind.reading, $0) }
        // Events that carry a position follow the same retention as the readings.
        let positions = now.addingTimeInterval(-Double(max(1, family.retention.days)) * 86_400)
        gone += events.values.filter { event in
            event.date < month || (event.coordinate != nil && (event.date < positions || event.date < family.historyErasedAt ?? .distantPast))
        }
        .map { (.event, $0.id) }
        gone += usage.values.filter { $0.day < oldest }.map { (.usage, $0.id) }
        gone += grants.values.filter { $0.day < oldest }.map { (.grant, $0.id) }
        gone += requests.values.filter { $0.createdAt < month }.map { (.request, $0.id) }
        gone += answers.values.filter { $0.updatedAt < month }.map { (.answer, $0.id) }
        return gone
    }

    /// Every record that belongs to one child, for when a parent removes them.
    public func records(ofChild id: String) -> [(RecordKind, String)] {
        var all: [(RecordKind, String)] = [(.child, id)]
        if locationAsks[id] != nil { all.append((.locationAsk, id)) }
        let ownMissions = missions.values.filter { $0.childID == id }.map(\.id)
        all += ownMissions.map { (.mission, $0) } + ownMissions.filter { reports[$0] != nil }.map { (.missionReport, $0) }
        let ownRequests = requests.values.filter { $0.childID == id }.map(\.id)
        all += ownRequests.map { (.request, $0) } + ownRequests.filter { answers[$0] != nil }.map { (.answer, $0) }
        all += grants.values.filter { $0.childID == id }.map { (.grant, $0.id) }
        all += devices.values.filter { $0.childID == id }.map { (.device, $0.id) }
        all += appLists.values.filter { $0.childID == id }.map { (.appList, $0.id) }
        all += usage.values.filter { $0.childID == id }.map { (.usage, $0.id) }
        all += redemptions.values.filter { $0.childID == id }.map { (.redemption, $0.id) }
        all += readings.values.filter { $0.childID == id }.map { (.reading, $0.id) }
        all += events.values.filter { $0.childID == id }.map { (.event, $0.id) }
        return all
    }

    /// Everything only adults may write, except who the adults are.
    public func rules() throws -> [SyncRecord] {
        try children.values.map { try SyncRecord($0) } + places.values.map { try SyncRecord($0) } + missions.values.map { try SyncRecord($0) }
            + grants.values.map { try SyncRecord($0) } + answers.values.map { try SyncRecord($0) }
            + locationAsks.values.map { try SyncRecord($0) } + settings.values.map { try SyncRecord($0) }
    }

    /// This device's copy of a family-wide record, ready to send again.
    public func record(_ kind: RecordKind, id: String) -> SyncRecord? {
        switch kind {
        case .familySettings: settings[id].flatMap { try? SyncRecord($0) }
        case .trust: trusts[id].flatMap { try? SyncRecord($0) }
        default: nil
        }
    }

    /// The PIN digest lives in the Keychain, so it is taken out before the state is written to disk and put back after.
    public mutating func setPINDigest(_ pin: PINRecord?) { settings[FamilySettings.sharedID]?.pin = pin }

    // MARK: Questions

    public var family: FamilySettings { settings[FamilySettings.sharedID] ?? FamilySettings(updatedAt: .distantPast) }
    public var trustedAdults: [String: String] { trusts[FamilyTrust.sharedID]?.accounts ?? [:] }
    /// Names of the devices whose app is older than `format`: saving there could drop what they cannot read.
    public func devicesBehind(_ format: Int = DataFormat.current) -> [String] {
        let children = devices.values.filter { family.approvedDevices.contains($0.id) && ($0.format ?? 1) < format }.map(\.name)
        let adults = guardians.values.filter { trustedAdults[$0.id] != nil && ($0.format ?? 1) < format }.map(\.name)
        return (children + adults).sorted()
    }

    /// Whether another device already runs a newer app than `format`.
    public func isBehind(_ format: Int = DataFormat.current) -> Bool {
        devices.values.contains { ($0.format ?? 1) > format } || guardians.values.contains { ($0.format ?? 1) > format }
    }

    public var sortedGuardians: [Guardian] { guardians.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) } }
    public var sortedChildren: [ChildProfile] { children.values.sorted { ($0.age, $0.name, $0.id) < ($1.age, $1.name, $1.id) } }
    public var sortedPlaces: [Place] { places.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) } }

    public func devices(of childID: String) -> [Device] {
        devices.values.filter { $0.childID == childID }.sorted { ($0.pairedAt, $0.id) < ($1.pairedAt, $1.id) }
    }

    public var unconfirmedDevices: [Device] {
        devices.values.filter { !family.approvedDevices.contains($0.id) }.sorted { $0.pairedAt < $1.pairedAt }
    }

    /// Every app found on the child's Macs, by name.
    public func installedApps(of childID: String) -> [InstalledApp] {
        var seen = Set<String>()
        return appLists.values.filter { $0.childID == childID }.sorted { $0.id < $1.id }.flatMap(\.apps)
            .filter { seen.insert($0.bundleID).inserted }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public func usage(of childID: String) -> [Usage] { usage.values.filter { $0.childID == childID } }

    public func missions(of childID: String) -> [Mission] {
        missions.values.filter { $0.childID == childID }.sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
    }

    public func state(of mission: Mission) -> MissionState { MissionBoard.state(of: mission, report: reports[mission.id]) }

    public func balance(of childID: String) -> Int {
        MissionBoard.balance(missions: missions(of: childID), redemptions: redemptions.values.filter { $0.childID == childID })
    }

    public func requests(of childID: String? = nil) -> [TimeRequest] {
        requests.values.filter { childID == nil || $0.childID == childID }.sorted { $0.createdAt > $1.createdAt }
    }

    public func pendingRequests(now: Date) -> [TimeRequest] {
        requests().filter { RequestState.of($0, answer: answers[$0.id], now: now) == .pending }
    }

    public func readings(of childID: String) -> [Reading] {
        readings.values.filter { $0.childID == childID }.sorted { $0.date < $1.date }
    }

    public func events(of childID: String? = nil) -> [Event] {
        events.values.filter { childID == nil || $0.childID == childID }.sorted { ($0.date, $0.id) > ($1.date, $1.id) }
    }

    public func redeemed(by childID: String, on day: DayKey) -> Int {
        MissionBoard.honoured(redemptions.values.filter { $0.childID == childID }, missions: missions(of: childID))
            .filter { $0.day == day }.reduce(0) { $0 + $1.minutes }
    }

    public func status(of childID: String, now: Date, calendar: Calendar) -> RuleStatus? {
        guard let child = children[childID] else { return nil }
        let day = DayKey(now, calendar: calendar)
        let today = usage(of: childID).filter { $0.day == day }
        return RuleEngine(calendar: calendar).status(
            rules: child.rules,
            used: today.reduce(0) { $0 + $1.total },
            usedByGroup: today.reduce(into: [:]) { $0.merge($1.byGroup, uniquingKeysWith: +) },
            grants: grants.values.filter { $0.childID == childID },
            redeemed: redeemed(by: childID, on: day), now: now)
    }
}
