import Foundation

/// What a child's device needs to apply the rules on its own, with no network.
public struct EnforcementInput: Codable, Hashable, Sendable {
    public var childID: String
    public var deviceID: String
    public var rules: RuleSet
    public var grants: [Grant]
    /// The day `redeemed` and the usage elsewhere refer to. On any other day they count as zero.
    public var day: DayKey
    public var redeemed: Int
    /// Use on the child's other devices, which counts towards the same limit.
    public var usedElsewhere: Int
    public var groupsElsewhere: [String: Int]

    public init(child: ChildProfile, deviceID: String, state: FamilyState, now: Date, calendar: Calendar) {
        childID = child.id
        self.deviceID = deviceID
        rules = child.rules
        day = DayKey(now, calendar: calendar)
        let today = day
        // Time given late in the evening still runs past midnight, so the ones still going are kept too.
        grants = state.grants.values.filter { $0.childID == child.id && ($0.day >= today || $0.isRunning(at: now)) }.sorted { $0.id < $1.id }
        redeemed = state.redeemed(by: child.id, on: day)
        let others = state.usage(of: child.id).filter { $0.day == today && $0.deviceID != deviceID }
        usedElsewhere = others.reduce(0) { $0 + $1.total }
        groupsElsewhere = others.reduce(into: [:]) { $0.merge($1.byGroup, uniquingKeysWith: +) }
    }

    public func status(used: Int, byGroup: [String: Int], now: Date, calendar: Calendar) -> RuleStatus {
        let current = DayKey(now, calendar: calendar) == day
        return RuleEngine(calendar: calendar).status(
            rules: rules, used: used + (current ? usedElsewhere : 0),
            usedByGroup: current ? byGroup.merging(groupsElsewhere, uniquingKeysWith: +) : byGroup,
            grants: grants, redeemed: current ? redeemed : 0, now: now)
    }
}
