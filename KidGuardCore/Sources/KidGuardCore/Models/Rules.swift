import Foundation

public enum Tint: String, Codable, CaseIterable, Sendable { case orange, amber, blue, green, red, violet, teal, pink }

public struct Schedule: Codable, Hashable, Identifiable, Sendable {
    public enum Kind: String, Codable, CaseIterable, Sendable { case bedtime, school, study, custom }

    public var id: String
    public var kind: Kind
    /// Only used by custom schedules; the others are named in the interface language.
    public var name: String
    public var days: Set<Weekday>
    public var start: TimeOfDay
    /// At or before `start` means the schedule ends on the following day.
    public var end: TimeOfDay
    public var isEnabled: Bool

    public init(id: String = UUID().uuidString, kind: Kind, name: String = "", days: Set<Weekday>,
                start: TimeOfDay, end: TimeOfDay, isEnabled: Bool = true) {
        self.id = id; self.kind = kind; self.name = name; self.days = days
        self.start = start; self.end = end; self.isEnabled = isEnabled
    }
}

extension Schedule {
    public func with(id: String) -> Schedule {
        var copy = self
        copy.id = id
        return copy
    }

    /// Whether the two are ever in force at the same moment of the week.
    public func overlaps(_ other: Schedule) -> Bool {
        let week = 7 * 1440
        func spans(_ schedule: Schedule) -> [Range<Int>] {
            let length = (schedule.end.minutes - schedule.start.minutes + 1440) % 1440
            return schedule.days.map { day in
                let start = (day.rawValue - 1) * 1440 + schedule.start.minutes
                return start..<(start + (length == 0 ? 1440 : length))
            }
        }
        let theirs = spans(other)
        return spans(self).contains { mine in
            theirs.contains { span in [-week, 0, week].contains { mine.overlaps((span.lowerBound + $0)..<(span.upperBound + $0)) } }
        }
    }
}

/// One schedule, different on a single day: later to bed on a special evening, or no study on a day off.
/// The day after, the schedule is back as usual without anyone touching it.
public struct ScheduleChange: Codable, Hashable, Sendable {
    public var scheduleID: String
    /// The day the changed window starts, so a bedtime past midnight still belongs to the evening.
    public var day: DayKey
    /// Both nil: the schedule rests that day.
    public var start: TimeOfDay?
    public var end: TimeOfDay?

    public init(scheduleID: String, day: DayKey, start: TimeOfDay? = nil, end: TimeOfDay? = nil) {
        self.scheduleID = scheduleID; self.day = day; self.start = start; self.end = end
    }

    public var skips: Bool { start == nil || end == nil }
}

public enum GroupPolicy: Codable, Hashable, Sendable {
    case allowed, limited(minutes: Int), blocked, alwaysAllowed
}

public struct InstalledApp: Codable, Hashable, Identifiable, Sendable {
    public var bundleID: String
    public var name: String
    /// A small PNG, only sent by Macs. iPhone and iPad never reveal which apps were picked.
    public var icon: Data?
    public var id: String { bundleID }

    public init(bundleID: String, name: String, icon: Data? = nil) {
        self.bundleID = bundleID; self.name = name; self.icon = icon
    }
}

public struct AppGroup: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var symbol: String
    public var tint: Tint
    public var policy: GroupPolicy
    /// Bundle identifiers, used on Macs. iPhone and iPad keep their opaque tokens on the device.
    public var macApps: Set<String>
    /// Blocked for now, whatever the policy says, until this moment. Always allowed groups are left alone.
    public var blockedUntil: Date?
    /// When that was decided: extra time given before it no longer opens the group.
    public var blockedSince: Date?

    public init(id: String = UUID().uuidString, name: String, symbol: String, tint: Tint,
                policy: GroupPolicy = .allowed, macApps: Set<String> = [], blockedUntil: Date? = nil, blockedSince: Date? = nil) {
        self.id = id; self.name = name; self.symbol = symbol; self.tint = tint
        self.policy = policy; self.macApps = macApps; self.blockedUntil = blockedUntil; self.blockedSince = blockedSince
    }

    public func activeBlock(at now: Date) -> Date? {
        guard policy != .alwaysAllowed, let blockedUntil, now < blockedUntil else { return nil }
        return blockedUntil
    }
}

public struct WebFilter: Codable, Hashable, Sendable {
    public var limitsAdultContent: Bool
    public var blocked: [String]
    public var allowed: [String]

    public init(limitsAdultContent: Bool = true, blocked: [String] = [], allowed: [String] = []) {
        self.limitsAdultContent = limitsAdultContent; self.blocked = blocked; self.allowed = allowed
    }

    /// Reduces what people paste ("https://www.Example.com/page") to a bare domain, or nil when it is not one.
    public static func domain(from text: String) -> String? {
        var value = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let scheme = value.range(of: "://") { value = String(value[scheme.upperBound...]) }
        value = String(value.prefix { !"/?#:".contains($0) })
        if value.hasPrefix("www.") { value.removeFirst(4) }
        let labels = value.split(separator: ".", omittingEmptySubsequences: false)
        let valid = labels.count >= 2 && labels.allSatisfy { label in
            !label.isEmpty && label.count <= 63 && !label.hasPrefix("-") && !label.hasSuffix("-")
                && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
        }
        return valid ? value : nil
    }
}

public struct Pause: Codable, Hashable, Sendable {
    public var since: Date
    /// Nil means until a parent resumes.
    public var until: Date?
    public init(since: Date, until: Date?) { self.since = since; self.until = until }
    public func isActive(at now: Date) -> Bool { until.map { now < $0 } ?? true }
}

public struct RuleSet: Codable, Hashable, Sendable {
    /// Minutes per weekday. A missing day has no limit.
    public var dailyLimits: [Weekday: Int]
    public var schedules: [Schedule]
    public var groups: [AppGroup]
    public var web: WebFilter
    public var pause: Pause?
    /// School holidays: school and study schedules stay quiet until this moment.
    public var holidayUntil: Date?
    /// Stored as optional so rules saved before these existed still read.
    private var dayChanges: [ScheduleChange]?
    public static let maximumChanges = 32

    /// Changes for a single day. Old ones do no harm and are tidied away when another is made.
    public var changes: [ScheduleChange] {
        get { dayChanges ?? [] }
        set { dayChanges = newValue.isEmpty ? nil : Array(newValue.suffix(Self.maximumChanges)) }
    }

    public func change(of scheduleID: String, on day: DayKey) -> ScheduleChange? {
        changes.last { $0.scheduleID == scheduleID && $0.day == day }
    }

    /// Sets or clears one day's change, forgetting those older than `oldest`.
    public mutating func setChange(_ change: ScheduleChange?, of scheduleID: String, on day: DayKey, keepingFrom oldest: DayKey) {
        let known = Set(schedules.map(\.id))
        var list = changes.filter { $0.day >= oldest && known.contains($0.scheduleID) && !($0.scheduleID == scheduleID && $0.day == day) }
        if let change { list.append(change) }
        changes = list
    }

    public init(dailyLimits: [Weekday: Int] = [:], schedules: [Schedule] = [], groups: [AppGroup] = [],
                web: WebFilter = WebFilter(), pause: Pause? = nil, holidayUntil: Date? = nil) {
        self.dailyLimits = dailyLimits; self.schedules = schedules; self.groups = groups
        self.web = web; self.pause = pause; self.holidayUntil = holidayUntil
    }

    public func isOnHoliday(at now: Date) -> Bool { holidayUntil.map { now < $0 } ?? false }
}
