import Foundation

/// A child's rules as a file, to keep a copy or to start another child from it. It holds no names, places or use.
public struct RulesFile: Codable, Equatable, Sendable {
    public enum Problem: Error, Equatable { case unreadable, newerVersion }
    public static let currentVersion = 1
    /// As many as the system can follow.
    public static let maximumSchedules = 16, maximumGroups = 40

    public struct Group: Codable, Equatable, Sendable {
        public var name: String, symbol: String, tint: Tint, policy: GroupPolicy
    }

    public var version = Self.currentVersion
    /// Minutes, by day of the week from 1 (Sunday) to 7.
    public var dailyLimits: [Int: Int]
    public var schedules: [Schedule]
    public var groups: [Group]
    public var web: WebFilter

    public init(_ rules: RuleSet) {
        dailyLimits = Dictionary(uniqueKeysWithValues: rules.dailyLimits.map { ($0.key.rawValue, $0.value) })
        schedules = rules.schedules
        groups = rules.groups.map { Group(name: $0.name, symbol: $0.symbol, tint: $0.tint, policy: $0.policy) }
        web = rules.web
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(self)
    }

    /// Reads and tidies a file that may come from anywhere.
    public init(data: Data) throws {
        struct Header: Decodable { var version: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else { throw Problem.unreadable }
        guard header.version <= Self.currentVersion else { throw Problem.newerVersion }
        guard var file = try? JSONDecoder().decode(Self.self, from: data) else { throw Problem.unreadable }
        file.dailyLimits = file.dailyLimits.filter { Weekday(rawValue: $0.key) != nil }.mapValues { min(1440, max(0, $0)) }
        file.schedules = file.schedules.filter { schedule in
            let length = (schedule.end.minutes - schedule.start.minutes + 1440) % 1440
            return !schedule.days.isEmpty && (0..<1440).contains(schedule.start.minutes) && (0..<1440).contains(schedule.end.minutes) && (length == 0 || length >= 15)
        }.prefix(Self.maximumSchedules).map { $0.with(id: UUID().uuidString) }
        file.groups = file.groups.prefix(Self.maximumGroups).filter { !$0.name.trimmingCharacters(in: .whitespaces).isEmpty }.map { group in
            var group = group
            if case .limited(let minutes) = group.policy { group.policy = .limited(minutes: min(1440, max(0, minutes))) }
            return group
        }
        file.web.blocked = file.web.blocked.compactMap(WebFilter.domain)
        file.web.allowed = file.web.allowed.compactMap(WebFilter.domain)
        self = file
    }

    /// Groups with the same name keep the apps already chosen for them; other groups stay as they are.
    public func applied(to rules: RuleSet) -> RuleSet {
        var result = rules
        result.dailyLimits = Dictionary(uniqueKeysWithValues: dailyLimits.compactMap { day, minutes in Weekday(rawValue: day).map { ($0, minutes) } })
        result.schedules = schedules
        result.web = web
        for group in groups {
            if let index = result.groups.firstIndex(where: { $0.name.localizedCaseInsensitiveCompare(group.name) == .orderedSame }) {
                result.groups[index].policy = group.policy
            } else {
                result.groups.append(AppGroup(name: group.name, symbol: group.symbol, tint: group.tint, policy: group.policy))
            }
        }
        return result
    }
}
