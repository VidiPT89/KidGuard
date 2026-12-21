import Foundation

/// The figures behind the sentences that sum up a child's day.
public struct DaySummary: Equatable, Sendable {
    public var used: Int
    /// Minutes below the allowance, negative when over it. Nil on a day with no limit.
    public var margin: Int?
    public var topGroup: AppGroup?

    public init(status: RuleStatus) {
        used = status.used
        margin = status.allowance.map { $0 - status.used }
        topGroup = status.groups.filter { $0.used > 0 }.max { ($0.used, $1.id) < ($1.used, $0.id) }?.group
    }
}

public struct WeeklyReport: Equatable, Sendable {
    public struct Day: Equatable, Identifiable, Sendable {
        public var key: DayKey
        public var date: Date
        public var minutes: Int
        public var id: DayKey { key }
    }

    /// Seven days ending today, oldest first.
    public var days: [Day]
    public var total: Int
    public var average: Int
    public var previousTotal: Int
    /// Change against the seven days before, or nil when there is nothing to compare with.
    public var trend: Double?
    public var byGroup: [String: Int]
    public var byDevice: [String: Int]

    public init(usage: [Usage], now: Date, calendar: Calendar) {
        let today = calendar.startOfDay(for: now)
        let perDay = Dictionary(grouping: usage, by: \.day)
        func day(_ back: Int) -> Day {
            let date = calendar.date(byAdding: .day, value: -back, to: today) ?? today
            let key = DayKey(date, calendar: calendar)
            return Day(key: key, date: date, minutes: (perDay[key] ?? []).reduce(0) { $0 + $1.total })
        }
        days = (0..<7).reversed().map(day)
        total = days.reduce(0) { $0 + $1.minutes }
        average = total / 7
        previousTotal = (7..<14).reduce(0) { $0 + day($1).minutes }
        trend = previousTotal == 0 ? nil : Double(total - previousTotal) / Double(previousTotal)
        byGroup = days.flatMap { perDay[$0.key] ?? [] }.reduce(into: [:]) { sum, item in
            sum.merge(item.byGroup, uniquingKeysWith: +)
        }
        byDevice = days.flatMap { perDay[$0.key] ?? [] }.reduce(into: [:]) { $0[$1.deviceID, default: 0] += $1.total }
    }
}
