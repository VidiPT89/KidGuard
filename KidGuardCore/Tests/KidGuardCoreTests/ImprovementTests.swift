import Foundation
import Testing
@testable import KidGuardCore

@Suite struct WarningTests {
    let limited = RuleSet(dailyLimits: Dictionary(uniqueKeysWithValues: Weekday.allCases.map { ($0, 60) }),
                          groups: [AppGroup(id: "g", name: "Games", symbol: "x", tint: .blue, policy: .limited(minutes: 30))])
    let now = moment(2026, 3, 4, 17)

    private func due(_ before: Int, _ after: Int, group: (Int, Int) = (0, 0)) -> [TimeWarning] {
        TimeWarning.due(from: evaluate(limited, used: before, groups: ["g": group.0], at: now), at: now,
                        to: evaluate(limited, used: after, groups: ["g": group.1], at: now), now: now)
    }

    @Test func eachMarkIsSaidOnce() {
        #expect(due(44, 45) == [.day(minutes: 15)])
        #expect(due(45, 46).isEmpty)
        #expect(due(54, 55) == [.day(minutes: 5)])
        #expect(due(58, 59) == [.day(minutes: 1)])
    }

    @Test func aJumpGivesOnlyTheClosestMark() { #expect(due(30, 57) == [.day(minutes: 5)]) }

    @Test func nothingIsSaidWhenTimeIsOver() { #expect(due(50, 60).isEmpty) }

    @Test func groupsWarnToo() { #expect(due(20, 20, group: (24, 25)) == [.group(name: "Games", minutes: 5)]) }

    @Test func schedulesWarnFiveMinutesBefore() {
        let rules = RuleSet(schedules: [Schedule(kind: .bedtime, days: everyDay, start: TimeOfDay(21, 0), end: TimeOfDay(7, 0))])
        func check(_ from: Date, _ to: Date) -> Int {
            TimeWarning.due(from: evaluate(rules, at: from), at: from, to: evaluate(rules, at: to), now: to).count
        }
        #expect(check(moment(2026, 3, 4, 20, 54), moment(2026, 3, 4, 20, 55)) == 1)
        #expect(check(moment(2026, 3, 4, 20, 55), moment(2026, 3, 4, 20, 56)) == 0)
        #expect(check(moment(2026, 3, 4, 20, 58), moment(2026, 3, 4, 21, 0)) == 0)
    }
}

@Suite struct HolidayTests {
    let rules = RuleSet(schedules: [
        Schedule(id: "school", kind: .school, days: everyDay, start: TimeOfDay(8, 30), end: TimeOfDay(15, 30)),
        Schedule(id: "bed", kind: .bedtime, days: everyDay, start: TimeOfDay(21, 30), end: TimeOfDay(7, 0))
    ], holidayUntil: moment(2026, 4, 13))

    @Test func schoolRestsButBedtimeStays() {
        #expect(evaluate(rules, at: moment(2026, 4, 8, 10)).state == .free)
        #expect(evaluate(rules, at: moment(2026, 4, 8, 22)).isBlocked)
        #expect(evaluate(rules, at: moment(2026, 4, 8, 7, 30)).next?.schedule.id == "bed")
    }

    @Test func schoolIsBackOnTheDay() {
        #expect(evaluate(rules, at: moment(2026, 4, 13, 10)).isBlocked)
        #expect(evaluate(rules, at: moment(2026, 4, 12, 23)).next?.schedule.id == "school")
    }

    @Test func theDayIsCutAtMidnight() {
        let day = RuleEngine(calendar: lisbon).today(rules, now: moment(2026, 4, 14, 12))
        #expect(day.map(\.schedule.id) == ["bed", "school", "bed"])
        #expect(day.first?.start == moment(2026, 4, 14) && day.last?.end == moment(2026, 4, 15))
        #expect(RuleEngine(calendar: lisbon).today(rules, now: moment(2026, 4, 8, 12)).map(\.schedule.id) == ["bed", "bed"])
    }
}

@Suite struct ConfirmationTests {
    @Test func aDeviceConfirmsTheVersionItApplies() {
        let date = moment(2026, 3, 4, 12)
        let child = ChildProfile(id: "c", name: "A", age: 9, style: .child, tint: .blue, updatedAt: date)
        var device = Device(id: "d", childID: "c", name: "iPad", model: .iPad, pairedAt: date, updatedAt: date)
        #expect(!device.applies(child))
        device.rulesVersion = date.addingTimeInterval(-60)
        #expect(!device.applies(child))
        device.rulesVersion = date
        #expect(device.applies(child))
    }

    /// Families saved by an earlier version must still open.
    @Test func olderRecordsStillOpen() throws {
        let date = moment(2026, 3, 4, 12)
        let request = try JSONEncoder().encode(TimeRequest(id: "r", childID: "c", createdAt: date))
        #expect(!String(decoding: request, as: UTF8.self).contains("minutes"))
        #expect(try JSONDecoder().decode(TimeRequest.self, from: request).minutes == nil)
        let rules = try JSONEncoder().encode(RuleSet())
        #expect(try JSONDecoder().decode(RuleSet.self, from: rules).holidayUntil == nil)
    }
}

@Suite struct DaySummaryTests {
    @Test func saysHowFarFromTheLimitAndWhatWasUsedMost() {
        let rules = RuleSet(dailyLimits: Dictionary(uniqueKeysWithValues: Weekday.allCases.map { ($0, 60) }), groups: [
            AppGroup(id: "a", name: "Games", symbol: "x", tint: .blue), AppGroup(id: "b", name: "Video", symbol: "x", tint: .red)])
        let now = moment(2026, 3, 4, 17)
        let under = DaySummary(status: evaluate(rules, used: 40, groups: ["a": 10, "b": 25], at: now))
        #expect(under.margin == 20 && under.topGroup?.id == "b")
        #expect(DaySummary(status: evaluate(rules, used: 75, at: now)).margin == -15)
        #expect(DaySummary(status: evaluate(RuleSet(), used: 5, at: now)).margin == nil)
    }
}

@Suite struct OverlapTests {
    private func schedule(_ days: Set<Weekday>, _ start: TimeOfDay, _ end: TimeOfDay) -> Schedule { Schedule(kind: .custom, days: days, start: start, end: end) }

    @Test func findsOverlapsAcrossMidnightAndTheEndOfTheWeek() {
        let saturdayNight = schedule([.saturday], TimeOfDay(22, 0), TimeOfDay(8, 0))
        #expect(saturdayNight.overlaps(schedule([.sunday], TimeOfDay(7, 0), TimeOfDay(9, 0))))
        #expect(!saturdayNight.overlaps(schedule([.sunday], TimeOfDay(8, 0), TimeOfDay(9, 0))))
        #expect(!saturdayNight.overlaps(schedule([.monday], TimeOfDay(7, 0), TimeOfDay(9, 0))))
        #expect(schedule([.monday], TimeOfDay(9, 0), TimeOfDay(10, 0)).overlaps(schedule([.monday], TimeOfDay(9, 30), TimeOfDay(9, 45))))
    }
}
