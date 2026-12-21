import Foundation
import Testing
@testable import KidGuardCore

@Suite struct RuleEngineTests {
    // 2026-12-21 is a Monday.
    let monday = moment(2026, 12, 21, 17)

    @Test func timeLeftFollowsTheDayOfTheWeek() {
        let rules = RuleSet(dailyLimits: [.monday: 120, .saturday: 180])
        #expect(evaluate(rules, used: 45, at: monday).remaining == 75)
        #expect(evaluate(rules, used: 45, at: moment(2026, 12, 26, 12)).remaining == 135)
        let sunday = evaluate(rules, used: 900, at: moment(2026, 12, 27, 12))
        #expect(sunday.remaining == nil && sunday.state == .free)
    }

    @Test func limitIsReachedAndExtraMinutesReopen() {
        let rules = RuleSet(dailyLimits: [.monday: 60])
        #expect(evaluate(rules, used: 60, at: monday).state == .limitReached)
        #expect(evaluate(rules, used: 75, at: monday).remaining == 0)
        let extended = evaluate(rules, used: 60, grants: [grant(15, at: monday)], redeemed: 10, at: monday)
        #expect(extended.state == .free && extended.remaining == 25 && extended.extra == 25)
    }

    @Test func zeroMinutesBlocksTheWholeDay() {
        let status = evaluate(RuleSet(dailyLimits: [.monday: 0]), at: monday)
        #expect(status.state == .limitReached && status.progress == 1)
    }

    @Test func yesterdaysExtraMinutesDoNotCarryOver() {
        let rules = RuleSet(dailyLimits: [.monday: 60])
        #expect(evaluate(rules, used: 60, grants: [grant(30, at: moment(2026, 12, 20, 20))], at: monday).remaining == 0)
    }

    @Test func bedtimeCrossesMidnight() {
        let bed = Schedule(kind: .bedtime, days: [.monday], start: TimeOfDay(21, 30), end: TimeOfDay(7, 30))
        let rules = RuleSet(schedules: [bed])
        #expect(!evaluate(rules, at: moment(2026, 12, 21, 21, 29)).isBlocked)
        #expect(evaluate(rules, at: moment(2026, 12, 21, 21, 30)).isBlocked)
        // Tuesday morning still belongs to Monday's night, Monday morning does not.
        #expect(evaluate(rules, at: moment(2026, 12, 22, 7, 29)).isBlocked)
        #expect(!evaluate(rules, at: moment(2026, 12, 22, 7, 30)).isBlocked)
        #expect(!evaluate(rules, at: moment(2026, 12, 21, 3)).isBlocked)
    }

    @Test func nightsKeepTheirWallClockTimesWhenTheClockChanges() {
        let bed = Schedule(kind: .bedtime, days: everyDay, start: TimeOfDay(22), end: TimeOfDay(7))
        let engine = RuleEngine(calendar: lisbon)
        // Lisbon springs forward on 2026-03-29 and falls back on 2026-10-25.
        let spring = engine.activeWindow([bed], now: moment(2026, 3, 28, 23))!
        #expect(spring.end == moment(2026, 3, 29, 7) && spring.end.timeIntervalSince(spring.start) == 8 * 3600)
        let autumn = engine.activeWindow([bed], now: moment(2026, 10, 24, 23))!
        #expect(autumn.end == moment(2026, 10, 25, 7) && autumn.end.timeIntervalSince(autumn.start) == 10 * 3600)
    }

    @Test func aTimeSkippedByTheClockChangeStillHappens() {
        let odd = Schedule(kind: .custom, days: [.sunday], start: TimeOfDay(1, 30), end: TimeOfDay(5))
        let window = RuleEngine(calendar: lisbon).activeWindow([odd], now: moment(2026, 3, 29, 3))
        #expect(window != nil && window!.start <= moment(2026, 3, 29, 2, 30))
    }

    @Test func overlappingSchedulesHoldUntilTheLastEnds() {
        let study = Schedule(kind: .study, days: everyDay, start: TimeOfDay(16), end: TimeOfDay(18))
        let dinner = Schedule(kind: .custom, name: "Dinner", days: everyDay, start: TimeOfDay(17, 30), end: TimeOfDay(20))
        guard case .schedule(let window) = evaluate(RuleSet(schedules: [study, dinner]), at: moment(2026, 12, 21, 17, 45)).state else {
            Issue.record("Expected a schedule"); return
        }
        #expect(window.schedule.id == dinner.id && window.end == moment(2026, 12, 21, 20))
    }

    @Test func disabledSchedulesDoNothingAndTheNextOneIsFound() {
        let off = Schedule(kind: .study, days: everyDay, start: TimeOfDay(16), end: TimeOfDay(18), isEnabled: false)
        let bed = Schedule(kind: .bedtime, days: [.wednesday], start: TimeOfDay(21), end: TimeOfDay(7))
        let status = evaluate(RuleSet(schedules: [off, bed]), at: monday)
        #expect(status.state == .free && status.next?.start == moment(2026, 12, 23, 21))
    }

    @Test func aGrantGivenDuringAScheduleOpensItForThatLong() {
        let bed = Schedule(kind: .bedtime, days: everyDay, start: TimeOfDay(21), end: TimeOfDay(7))
        let rules = RuleSet(schedules: [bed])
        let extra = grant(30, at: moment(2026, 12, 21, 21, 10))
        #expect(evaluate(rules, grants: [extra], at: moment(2026, 12, 21, 21, 20)).state == .free)
        #expect(evaluate(rules, grants: [extra], at: moment(2026, 12, 21, 21, 41)).isBlocked)
        // Extra minutes from before bedtime add to the limit but do not push bedtime back.
        #expect(evaluate(rules, grants: [grant(30, at: moment(2026, 12, 21, 20, 50))], at: moment(2026, 12, 21, 21, 5)).isBlocked)
    }

    @Test func pauseWinsOverEverythingAndEnds() {
        var rules = RuleSet(dailyLimits: [.monday: 120], pause: Pause(since: monday, until: monday.addingTimeInterval(1800)))
        #expect(evaluate(rules, grants: [grant(60, at: monday)], at: monday).state == .paused(until: monday.addingTimeInterval(1800)))
        #expect(evaluate(rules, at: monday.addingTimeInterval(1800)).state == .free)
        rules.pause = Pause(since: monday, until: nil)
        #expect(evaluate(rules, at: monday.addingTimeInterval(1e6)).isBlocked)
    }

    @Test func groupsHaveTheirOwnLimits() {
        let games = AppGroup(id: "g", name: "Games", symbol: "", tint: .orange, policy: .limited(minutes: 30))
        let social = AppGroup(id: "s", name: "Social", symbol: "", tint: .blue, policy: .blocked)
        let books = AppGroup(id: "b", name: "Books", symbol: "", tint: .green, policy: .alwaysAllowed)
        let rules = RuleSet(groups: [games, social, books])
        let status = evaluate(rules, groups: ["g": 30, "b": 400], at: monday)
        #expect(status.groups.map(\.isBlocked) == [true, true, false])
        let opened = evaluate(rules, groups: ["g": 30], grants: [grant(15, at: monday, group: "g"), grant(30, at: monday, group: "s")], at: monday)
        #expect(opened.groups.map(\.isBlocked) == [false, false, false] && opened.groups[0].remaining == 15)
        #expect(opened.extra == 0, "Group minutes must not extend the day")
        let later = evaluate(rules, grants: [grant(30, at: monday, group: "s")], at: monday.addingTimeInterval(1801))
        #expect(later.groups[1].isBlocked)
    }

    @Test func domainsAreCleanedUp() {
        #expect(WebFilter.domain(from: " https://www.Example.com/page?x=1 ") == "example.com")
        #expect(WebFilter.domain(from: "sub.example.co.uk:8080") == "sub.example.co.uk")
        for bad in ["", "example", "exa mple.com", "-a.com", "a..com"] { #expect(WebFilter.domain(from: bad) == nil) }
    }
}
