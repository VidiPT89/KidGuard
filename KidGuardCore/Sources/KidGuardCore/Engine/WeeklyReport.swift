import Foundation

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
    }
}
