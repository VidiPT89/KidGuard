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

    public init(id: String = UUID().uuidString, name: String, symbol: String, tint: Tint,
                policy: GroupPolicy = .allowed, macApps: Set<String> = []) {
        self.id = id; self.name = name; self.symbol = symbol; self.tint = tint
        self.policy = policy; self.macApps = macApps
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

    public init(dailyLimits: [Weekday: Int] = [:], schedules: [Schedule] = [], groups: [AppGroup] = [],
                web: WebFilter = WebFilter(), pause: Pause? = nil) {
        self.dailyLimits = dailyLimits; self.schedules = schedules; self.groups = groups
        self.web = web; self.pause = pause
    }
}
