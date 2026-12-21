import Foundation

/// Same numbering as `Calendar`: Sunday is 1.
public enum Weekday: Int, Codable, CaseIterable, Sendable, Hashable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public init(_ date: Date, calendar: Calendar) {
        self = Weekday(rawValue: calendar.component(.weekday, from: date)) ?? .sunday
    }

    public static let mondayFirst: [Weekday] = [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday]
    public static let schoolDays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
}

public struct TimeOfDay: Codable, Hashable, Comparable, Sendable {
    /// Minutes since midnight, 0 to 1439.
    public var minutes: Int

    public init(minutes: Int) { self.minutes = ((minutes % 1440) + 1440) % 1440 }
    public init(_ hour: Int, _ minute: Int = 0) { self.init(minutes: hour * 60 + minute) }

    public var hour: Int { minutes / 60 }
    public var minute: Int { minutes % 60 }

    public static func < (a: Self, b: Self) -> Bool { a.minutes < b.minutes }

    /// The moment this time happens on a given day. A time skipped by the clock change moves to the next valid one.
    public func date(on day: Date, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: day)
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start)
            ?? start.addingTimeInterval(Double(minutes) * 60)
    }
}

/// A calendar day, independent of the time zone it was recorded in.
public struct DayKey: Codable, Hashable, Comparable, Sendable, CustomStringConvertible {
    public var year: Int, month: Int, day: Int

    public init(_ date: Date, calendar: Calendar) {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        year = parts.year ?? 0
        month = parts.month ?? 0
        day = parts.day ?? 0
    }

    public static func < (a: Self, b: Self) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
    public var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    public func date(calendar: Calendar) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }
}
