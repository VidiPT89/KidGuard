import Foundation
import Testing
@testable import KidGuardCore

@Suite struct RepeatingMissionTests {
    let monday = moment(2026, 3, 2, 18)

    func bed(_ days: Set<Weekday>?, for day: Date? = nil) -> Mission {
        Mission(id: "bed", childID: "c", title: "Make the bed", symbol: "x", minutes: 10, createdAt: moment(2026, 3, 2, 8), repeats: days, availableFrom: day)
    }

    @Test func aDailyMissionComesBackTomorrow() throws {
        let next = try #require(MissionBoard.next(after: bed(everyDay), now: monday, calendar: lisbon))
        #expect(next.availableFrom == moment(2026, 3, 3))
        #expect(next.seriesID == "bed" && next.verdict == nil && next.minutes == 10)
        #expect(!next.isAvailable(at: moment(2026, 3, 2, 23)) && next.isAvailable(at: moment(2026, 3, 3, 0, 1)))
        // The copy of the copy keeps the same series, and two approvals make the same copy.
        let after = try #require(MissionBoard.next(after: next, now: moment(2026, 3, 3, 19), calendar: lisbon))
        #expect(after.id == "bed~2026-03-04" && after.seriesID == "bed")
        #expect(MissionBoard.next(after: next, now: moment(2026, 3, 3, 19, 5), calendar: lisbon)?.id == after.id)
    }

    @Test func schoolDaysSkipTheWeekend() {
        let friday = bed(Weekday.schoolDays, for: moment(2026, 3, 6))
        #expect(MissionBoard.next(after: friday, now: moment(2026, 3, 6, 18), calendar: lisbon)?.availableFrom == moment(2026, 3, 9))
    }

    @Test func approvedLateItStillComesBackToday() {
        // Monday's mission approved on Wednesday: the next one is for Wednesday, not a day already gone.
        #expect(MissionBoard.next(after: bed(everyDay, for: moment(2026, 3, 2)), now: moment(2026, 3, 4, 9), calendar: lisbon)?.availableFrom == moment(2026, 3, 4))
    }

    @Test func aNewSchoolDaysMissionWaitsForMonday() {
        let saturday = moment(2026, 3, 7, 10)
        #expect(MissionBoard.firstDay(of: Weekday.schoolDays, from: saturday, calendar: lisbon) == moment(2026, 3, 9))
        #expect(MissionBoard.firstDay(of: everyDay, from: saturday, calendar: lisbon) == moment(2026, 3, 7))
    }

    @Test func theCopyIsTheSameWhoeverMakesIt() throws {
        // Dated at the start of its own day, so a late copy never looks newer than one already approved.
        let first = try #require(MissionBoard.next(after: bed(everyDay), now: monday, calendar: lisbon))
        let late = try #require(MissionBoard.next(after: bed(everyDay), now: moment(2026, 3, 2, 23), calendar: lisbon))
        #expect(first == late && first.updatedAt == moment(2026, 3, 3))
    }

    @Test func aOneOffMissionDoesNotComeBack() {
        #expect(MissionBoard.next(after: bed(nil), now: monday, calendar: lisbon) == nil)
        #expect(MissionBoard.next(after: bed([]), now: monday, calendar: lisbon) == nil)
        #expect(bed([]).repeats == nil)
    }
}
