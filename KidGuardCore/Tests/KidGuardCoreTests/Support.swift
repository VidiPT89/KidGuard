import Foundation
@testable import KidGuardCore

let lisbon: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "Europe/Lisbon")!
    return calendar
}()

func moment(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    lisbon.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

let everyDay = Set(Weekday.allCases)

func evaluate(_ rules: RuleSet, used: Int = 0, groups: [String: Int] = [:], grants: [Grant] = [], redeemed: Int = 0, at now: Date) -> RuleStatus {
    RuleEngine(calendar: lisbon).status(rules: rules, used: used, usedByGroup: groups, grants: grants, redeemed: redeemed, now: now)
}

func grant(_ minutes: Int, at date: Date, group: String? = nil) -> Grant {
    Grant(childID: "c", day: DayKey(date, calendar: lisbon), minutes: minutes, groupID: group, createdAt: date)
}
