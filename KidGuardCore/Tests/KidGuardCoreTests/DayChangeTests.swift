import Foundation
import Testing
@testable import KidGuardCore

@Suite struct DayChangeTests {
    let bed = Schedule(id: "bed", kind: .bedtime, days: everyDay, start: TimeOfDay(21, 30), end: TimeOfDay(7, 0))
    let study = Schedule(id: "study", kind: .study, days: everyDay, start: TimeOfDay(17, 0), end: TimeOfDay(18, 0))
    let saturday = DayKey(moment(2026, 3, 7), calendar: lisbon)

    func rules(_ changes: [ScheduleChange]) -> RuleSet {
        var rules = RuleSet(schedules: [bed, study])
        rules.changes = changes
        return rules
    }

    @Test func laterBedtimeOnlyThatEvening() {
        let later = rules([ScheduleChange(scheduleID: "bed", day: saturday, start: TimeOfDay(23, 0), end: TimeOfDay(9, 0))])
        #expect(evaluate(later, at: moment(2026, 3, 7, 22)).state == .free)
        #expect(evaluate(later, at: moment(2026, 3, 7, 23, 30)).isBlocked)
        // Past midnight the evening's change still counts, until its own end.
        #expect(evaluate(later, at: moment(2026, 3, 8, 8)).isBlocked)
        #expect(evaluate(later, at: moment(2026, 3, 8, 9, 30)).state == .free)
        // The next evening is as usual.
        #expect(evaluate(later, at: moment(2026, 3, 8, 22)).isBlocked)
        #expect(evaluate(later, at: moment(2026, 3, 7, 20)).next?.start == moment(2026, 3, 7, 23))
    }

    @Test func bedtimeMovedPastMidnightIsThatNight() {
        let late = rules([ScheduleChange(scheduleID: "bed", day: saturday, start: TimeOfDay(0, 30), end: TimeOfDay(8, 0))])
        #expect(evaluate(late, at: moment(2026, 3, 7, 23)).state == .free)
        #expect(evaluate(late, at: moment(2026, 3, 8, 1)).isBlocked)
        #expect(evaluate(late, at: moment(2026, 3, 8, 7, 30)).isBlocked)
        #expect(evaluate(late, at: moment(2026, 3, 8, 8, 30)).state == .free)
        #expect(RuleEngine(calendar: lisbon).changeMoments(late, after: moment(2026, 3, 7, 12)) == [moment(2026, 3, 8, 0, 30), moment(2026, 3, 8, 8)])
    }

    @Test func aScheduleCanRestForADay() {
        let off = rules([ScheduleChange(scheduleID: "study", day: saturday)])
        #expect(evaluate(off, at: moment(2026, 3, 7, 17, 30)).state == .free)
        #expect(evaluate(off, at: moment(2026, 3, 8, 17, 30)).isBlocked)
        #expect(RuleEngine(calendar: lisbon).today(off, now: moment(2026, 3, 7, 12)).map(\.schedule.id) == ["bed", "bed"])
    }

    @Test func theDayToChangeIsTheEveningUnderWay() {
        let engine = RuleEngine(calendar: lisbon)
        let plain = rules([])
        #expect(engine.changeableDay(of: bed, in: plain, now: moment(2026, 3, 8, 1)) == saturday)
        #expect(engine.changeableDay(of: bed, in: plain, now: moment(2026, 3, 8, 12)) == DayKey(moment(2026, 3, 8), calendar: lisbon))
        // Study is over for the day.
        #expect(engine.changeableDay(of: study, in: plain, now: moment(2026, 3, 7, 19)) == nil)
        // A study moved to the evening still has something left.
        let moved = rules([ScheduleChange(scheduleID: "study", day: saturday, start: TimeOfDay(19, 0), end: TimeOfDay(20, 0))])
        #expect(engine.changeableDay(of: study, in: moved, now: moment(2026, 3, 7, 19, 30)) == saturday)
    }

    @Test func changedTimesWakeTheDevice() {
        let later = rules([ScheduleChange(scheduleID: "bed", day: saturday, start: TimeOfDay(23, 0), end: TimeOfDay(9, 0)),
                           ScheduleChange(scheduleID: "study", day: saturday)])
        let moments = RuleEngine(calendar: lisbon).changeMoments(later, after: moment(2026, 3, 7, 12))
        #expect(moments == [moment(2026, 3, 7, 23), moment(2026, 3, 8, 9)])
        #expect(RuleEngine(calendar: lisbon).changeMoments(later, after: moment(2026, 3, 8, 10)).isEmpty)
        // With the warning, the device also wakes five minutes before the new start.
        #expect(RuleEngine(calendar: lisbon).changeMoments(later, after: moment(2026, 3, 7, 12), warningMinutes: 5).first == moment(2026, 3, 7, 22, 55))
        let window = try! #require(evaluate(later, at: moment(2026, 3, 7, 20)).next)
        #expect(RuleEngine(calendar: lisbon).isMoved(window))
        #expect(!RuleEngine(calendar: lisbon).isMoved(evaluate(later, at: moment(2026, 3, 8, 12)).next!))
    }

    @Test func settingAChangeTidiesOldOnes() {
        var rules = rules([ScheduleChange(scheduleID: "bed", day: DayKey(moment(2026, 3, 1), calendar: lisbon)),
                           ScheduleChange(scheduleID: "gone", day: saturday)])
        rules.setChange(ScheduleChange(scheduleID: "bed", day: saturday), of: "bed", on: saturday, keepingFrom: DayKey(moment(2026, 3, 6), calendar: lisbon))
        #expect(rules.changes == [ScheduleChange(scheduleID: "bed", day: saturday)])
        rules.setChange(nil, of: "bed", on: saturday, keepingFrom: saturday)
        #expect(rules.changes.isEmpty)
        #expect(rules == RuleSet(schedules: [bed, study]))
    }

    @Test func rulesWithoutChangesStillRead() throws {
        let old = #"{"dailyLimits":[],"schedules":[],"groups":[],"web":{"limitsAdultContent":true,"blocked":[],"allowed":[]}}"#
        #expect(try JSONDecoder().decode(RuleSet.self, from: Data(old.utf8)).changes.isEmpty)
        let saved = try JSONEncoder().encode(rules([ScheduleChange(scheduleID: "bed", day: saturday)]))
        #expect(try JSONDecoder().decode(RuleSet.self, from: saved).changes.count == 1)
    }
}
