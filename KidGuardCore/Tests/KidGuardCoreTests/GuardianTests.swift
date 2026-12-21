import Foundation
import Testing
@testable import KidGuardCore

private let demo = DemoFamily.make(now: t0, calendar: lisbon, language: .english)

@Suite struct TrustTests {
    let policy = TrustPolicy(owner: "ana", adults: ["rui"])

    @Test func onlyAdultsWriteRules() {
        #expect(policy.accepts(.child, from: "ana"))
        #expect(policy.accepts(.grant, from: "rui"))
        #expect(!policy.accepts(.child, from: "matilde"))
        #expect(!policy.accepts(.familySettings, from: "matilde"))
    }

    @Test func onlyTheOwnerChoosesTheAdults() {
        #expect(policy.accepts(.trust, from: "ana"))
        #expect(!policy.accepts(.trust, from: "rui"))
        #expect(!policy.accepts(.trust, from: "matilde"))
    }

    @Test func anyoneInvitedMayAskToJoin() { #expect(policy.accepts(.guardian, from: "someone")) }

    @Test func theOwnerCanSignEveryRuleAgain() throws {
        let state = demo
        let kinds = Set(try state.rules().map(\.kind))
        #expect(kinds.isSubset(of: Set(RecordKind.allCases.filter { $0.owner == .parent })) && kinds.contains(.child) && !kinds.contains(.trust))
    }

    @Test func aFamilySavedBeforeGuardiansStillOpens() throws {
        let data = try JSONEncoder().encode(demo)
        var old = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        old["guardians"] = nil
        old["trusts"] = nil
        let state = try JSONDecoder().decode(FamilyState.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(state.children.count == 2 && state.trustedAdults.isEmpty)
    }
}

@Suite struct BlockForNowTests {
    private func blocked(_ group: AppGroup, grants: [Grant] = [], at now: Date) -> Bool {
        RuleEngine(calendar: lisbon).status(rules: RuleSet(groups: [group]), used: 0, usedByGroup: [:], grants: grants, redeemed: 0, now: now).groups[0].isBlocked
    }

    @Test func aBlockEndsByItself() {
        let group = AppGroup(id: "g", name: "Games", symbol: "star", tint: .blue, blockedUntil: t0.addingTimeInterval(3600))
        #expect(blocked(group, at: t0))
        #expect(!blocked(group, at: t0.addingTimeInterval(3600)))
    }

    @Test func alwaysAllowedAppsStayOpen() {
        let group = AppGroup(id: "g", name: "Phone", symbol: "star", tint: .blue, policy: .alwaysAllowed, blockedUntil: t0.addingTimeInterval(3600))
        #expect(!blocked(group, at: t0))
    }

    @Test func onlyExtraTimeGivenAfterTheBlockOpensIt() {
        let group = AppGroup(id: "g", name: "Games", symbol: "star", tint: .blue, blockedUntil: t0.addingTimeInterval(3600), blockedSince: t0)
        func grant(_ offset: TimeInterval) -> Grant { Grant(childID: "c", day: DayKey(t0, calendar: lisbon), minutes: 30, groupID: "g", createdAt: t0.addingTimeInterval(offset)) }
        #expect(blocked(group, grants: [grant(-60)], at: t0.addingTimeInterval(120)))
        #expect(!blocked(group, grants: [grant(60)], at: t0.addingTimeInterval(120)))
    }
}

@Suite struct ReviewAndContactTests {
    @Test func aReviewIsAnsweredWithoutGivingTime() {
        let review = TimeRequest(childID: "c", asksReview: true, reason: "Homework is online", createdAt: t0)
        #expect(RequestState.of(review, answer: nil, now: t0.addingTimeInterval(2 * 86_400)) == .pending)
        #expect(RequestState.of(review, answer: nil, now: t0.addingTimeInterval(8 * 86_400)) == .expired)
        #expect(RequestState.of(review, answer: Answer(requestID: review.id, approvedMinutes: nil, message: "Ok", updatedAt: t0), now: t0) == .reviewed(message: "Ok"))
    }

    @Test(arguments: [("+351 912 345 678", "+351912345678"), ("912-345-678", "912345678"), ("112", "112")])
    func phoneNumbersCanBeDialled(_ typed: String, _ dialled: String) {
        #expect(TrustedContact(name: "A", phone: typed).dialled == dialled)
    }

    @Test(arguments: ["", "grandma", "12", "1234567890123456"])
    func otherTextCannot(_ typed: String) { #expect(TrustedContact(name: "A", phone: typed).dialled == nil) }
}

@Suite struct RulesFileTests {
    private var rules: RuleSet { demo.sortedChildren[0].rules }

    @Test func aFileBringsTheRulesBack() throws {
        let file = try RulesFile(data: RulesFile(rules).encoded())
        let result = file.applied(to: rules)
        #expect(result.dailyLimits == rules.dailyLimits && result.groups == rules.groups && result.web == rules.web)
        #expect(result.schedules.map(\.name) == rules.schedules.map(\.name))
    }

    @Test func itHoldsNoAppsOrIdentifiers() throws {
        let text = String(decoding: try RulesFile(rules).encoded(), as: UTF8.self)
        #expect(!text.contains("macApps") && !text.contains("blockedUntil"))
    }

    @Test func groupsKeepTheAppsAlreadyChosen() throws {
        var mine = RuleSet(groups: [AppGroup(id: "mine", name: "games", symbol: "star", tint: .blue, macApps: ["com.example.game"])])
        let source = RuleSet(groups: [AppGroup(name: "Games", symbol: "x", tint: .blue, policy: .blocked), AppGroup(name: "Video", symbol: "y", tint: .blue)])
        mine = RulesFile(source).applied(to: mine)
        #expect(mine.groups.count == 2)
        #expect(mine.groups[0].id == "mine" && mine.groups[0].policy == .blocked && mine.groups[0].macApps == ["com.example.game"])
    }

    @Test func strangeFilesAreRefusedOrTidied() throws {
        #expect(throws: RulesFile.Problem.unreadable) { try RulesFile(data: Data("hello".utf8)) }
        #expect(throws: RulesFile.Problem.newerVersion) { try RulesFile(data: Data(#"{"version": 99}"#.utf8)) }
        var file = RulesFile(rules)
        file.dailyLimits = [1: 99_999, 2: -5, 40: 10]
        file.schedules = Array(repeating: rules.schedules[0], count: 60)
        let read = try RulesFile(data: file.encoded())
        #expect(read.dailyLimits == [1: 1440, 2: 0])
        #expect(read.schedules.count == 16 && Set(read.schedules.map(\.id)).count == 16)
    }
}

@Suite struct DeviceTimeTests {
    @Test func theReportSplitsTimeByDevice() {
        let state = demo
        let child = state.sortedChildren.max { state.devices(of: $0.id).count < state.devices(of: $1.id).count }!
        let report = WeeklyReport(usage: state.usage(of: child.id), now: t0, calendar: lisbon)
        #expect(report.byDevice.values.reduce(0, +) == report.days.reduce(0) { $0 + $1.minutes })
    }
}
