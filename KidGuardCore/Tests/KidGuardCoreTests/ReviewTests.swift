import Foundation
import Testing
@testable import KidGuardCore

@Suite struct ReviewTests {
    let bed = Schedule(kind: .bedtime, days: everyDay, start: TimeOfDay(21, 30), end: TimeOfDay(7, 30))

    @Test func extraTimeGivenBeforeMidnightRunsPastIt() throws {
        let given = moment(2026, 12, 21, 23, 50)
        let child = ChildProfile(id: "c", name: "A", age: 9, style: .child, tint: .orange, rules: RuleSet(schedules: [bed]), updatedAt: given)
        var state = FamilyState()
        state.apply(try SyncRecord(child))
        state.apply(try SyncRecord(grant(30, at: given)))
        let after = moment(2026, 12, 22, 0, 10)
        let input = EnforcementInput(child: child, deviceID: "d", state: state, now: after, calendar: lisbon)
        #expect(input.grants.count == 1)
        #expect(input.status(used: 0, byGroup: [:], now: after, calendar: lisbon).state == .free)
        // Once it ends, bedtime is back.
        let later = moment(2026, 12, 22, 0, 25)
        #expect(EnforcementInput(child: child, deviceID: "d", state: state, now: later, calendar: lisbon)
            .status(used: 0, byGroup: [:], now: later, calendar: lisbon).isBlocked)
    }

    @Test func aGroupOpenedBeforeMidnightStaysOpenUntilTheTimeEnds() {
        let games = AppGroup(id: "g", name: "Games", symbol: "gamecontroller", tint: .orange, policy: .blocked)
        let opened = grant(30, at: moment(2026, 12, 21, 23, 50), group: "g")
        let status = evaluate(RuleSet(groups: [games]), grants: [opened], at: moment(2026, 12, 22, 0, 10))
        #expect(status.groups.first?.isBlocked == false)
        // Yesterday's minutes still do not add to today's limit.
        let limited = AppGroup(id: "g", name: "Games", symbol: "gamecontroller", tint: .orange, policy: .limited(minutes: 10))
        #expect(evaluate(RuleSet(groups: [limited]), groups: ["g": 10], grants: [opened], at: moment(2026, 12, 22, 0, 10)).groups.first?.remaining == 0)
    }

    @Test func familyWideRecordsCanBeSentAgain() throws {
        var state = FamilyState()
        state.apply(try SyncRecord(FamilySettings(updatedAt: moment(2026, 12, 21))))
        #expect(state.record(.familySettings, id: FamilySettings.sharedID) != nil)
        #expect(state.record(.place, id: "p") == nil)
    }
}

@Suite struct RetentionTests {
    @Test func positionsInEventsFollowTheRetention() throws {
        let now = moment(2026, 12, 21, 12)
        var state = FamilyState()
        var settings = FamilySettings(updatedAt: now)
        settings.retention = .none
        state.apply(try SyncRecord(settings))
        let old = Event(childID: "c", topic: .arrived, subject: "School", coordinate: Coordinate(38.7, -9.1), date: now.addingTimeInterval(-2 * 86_400))
        let plain = Event(childID: "c", topic: .missionDone, subject: "Room", date: now.addingTimeInterval(-2 * 86_400))
        state.apply(try SyncRecord(old))
        state.apply(try SyncRecord(plain))
        let gone = state.expired(now: now, calendar: lisbon).map(\.1)
        #expect(gone.contains(old.id) && !gone.contains(plain.id))
    }
}
