import Foundation
import Testing
@testable import KidGuardCore

let t0 = moment(2026, 12, 21, 12)

@Suite struct MissionTests {
    func approved(_ minutes: Int) -> Mission {
        var mission = Mission(childID: "c", title: "x", symbol: "", minutes: minutes, createdAt: t0)
        mission.verdict = .approved
        return mission
    }
    func redeem(_ minutes: Int, _ offset: Double) -> Redemption {
        Redemption(childID: "c", day: DayKey(t0, calendar: lisbon), minutes: minutes, updatedAt: t0.addingTimeInterval(offset))
    }

    @Test func balanceOnlyCountsApprovedMissions() {
        let open = Mission(childID: "c", title: "x", symbol: "", minutes: 50, createdAt: t0)
        #expect(MissionBoard.balance(missions: [approved(20), approved(15), open], redemptions: [redeem(15, 0)]) == 20)
    }

    @Test func minutesCannotBeSpentTwice() {
        let items = [redeem(15, 2), redeem(15, 1), redeem(5, 3), redeem(-40, 0)]
        #expect(MissionBoard.honoured(items, missions: [approved(20)]).map(\.minutes) == [15, 5])
        #expect(MissionBoard.balance(missions: [approved(20)], redemptions: items) == 0)
    }

    @Test func aReturnedMissionCanBeDoneAgain() {
        var mission = Mission(childID: "c", title: "x", symbol: "", minutes: 10, createdAt: t0)
        let first = MissionReport(missionID: mission.id, updatedAt: t0.addingTimeInterval(10))
        #expect(MissionBoard.state(of: mission, report: nil) == .open)
        #expect(MissionBoard.state(of: mission, report: first) == .waiting)
        mission.verdict = .returned
        mission.decidedAt = t0.addingTimeInterval(20)
        #expect(MissionBoard.state(of: mission, report: first) == .returned)
        #expect(MissionBoard.state(of: mission, report: MissionReport(missionID: mission.id, updatedAt: t0.addingTimeInterval(30))) == .waiting)
    }
}

@Suite struct RequestTests {
    let request = TimeRequest(childID: "c", createdAt: t0)

    @Test func lifeOfARequest() {
        #expect(RequestState.of(request, answer: nil, now: t0) == .pending)
        #expect(RequestState.of(request, answer: nil, now: t0.addingTimeInterval(13 * 3600)) == .expired)
        #expect(RequestState.of(request, answer: Answer(requestID: request.id, approvedMinutes: 30, updatedAt: t0), now: t0) == .approved(minutes: 30))
        let no = Answer(requestID: request.id, approvedMinutes: nil, message: "Homework first", updatedAt: t0)
        #expect(RequestState.of(request, answer: no, now: t0.addingTimeInterval(1e6)) == .declined(message: "Homework first"))
    }
}

@Suite struct GeofenceTests {
    let place = Place(id: "home", name: "Home", coordinate: Coordinate(41.15, -8.64), radius: 100, updatedAt: t0)
    /// A point `metres` north of the place.
    func north(_ metres: Double) -> Coordinate { Coordinate(41.15 + metres / 111_195, -8.64) }

    @Test func distanceIsRight() { #expect(abs(place.coordinate.distance(to: north(500)) - 500) < 1) }

    @Test func entryExitAndHysteresis() {
        var tracker = GeofenceTracker()
        #expect(tracker.update(coordinate: north(400), accuracy: 10, places: [place]).isEmpty)
        #expect(tracker.update(coordinate: north(90), accuracy: 10, places: [place]) == [.init(placeID: "home", entered: true)])
        // Just outside the radius, but within the margin: still home.
        #expect(tracker.update(coordinate: north(130), accuracy: 10, places: [place]).isEmpty)
        #expect(tracker.update(coordinate: north(95), accuracy: 10, places: [place]).isEmpty)
        #expect(tracker.update(coordinate: north(200), accuracy: 10, places: [place]) == [.init(placeID: "home", entered: false)])
    }

    @Test func theFirstReadingAndVagueReadingsAreSilent() {
        var tracker = GeofenceTracker()
        #expect(tracker.update(coordinate: north(0), accuracy: 10, places: [place]).isEmpty)
        #expect(tracker.inside == ["home"])
        #expect(tracker.update(coordinate: north(900), accuracy: 2_000, places: [place]).isEmpty)
        #expect(tracker.inside == ["home"])
    }

    @Test func aVagueStartDoesNotFakeAnArrival() {
        var tracker = GeofenceTracker()
        #expect(tracker.update(coordinate: north(900), accuracy: 2_000, places: [place]).isEmpty)
        #expect(tracker.update(coordinate: north(0), accuracy: 10, places: [place]).isEmpty)
        #expect(tracker.inside == ["home"])
    }

    @Test func aRemovedPlaceIsForgotten() {
        var tracker = GeofenceTracker()
        _ = tracker.update(coordinate: north(0), accuracy: 10, places: [place])
        #expect(tracker.update(coordinate: north(0), accuracy: 10, places: []).isEmpty && tracker.inside == [])
    }

    @Test func aDayBecomesStaysAndTrips() {
        let school = Place(id: "school", name: "School", coordinate: north(2_000), radius: 100, updatedAt: t0)
        let points: [(Double, Double)] = [(0, 0), (10, 60), (700, 120), (1_400, 180), (1_990, 240), (2_000, 600)]
        let readings = points.map { Reading(childID: "c", coordinate: north($0.0), accuracy: 10, date: t0.addingTimeInterval($0.1)) }
        let visits = Route.visits(readings, places: [place, school])
        #expect(visits.map(\.placeID) == ["home", nil, "school"])
        #expect(abs(visits[1].metres - 1_980) < 5)
        #expect(visits[2].end == t0.addingTimeInterval(600))
    }
}

@Suite struct HistoryTests {
    func reading(daysAgo: Double, child: String = "c") -> Reading {
        Reading(childID: child, coordinate: Coordinate(0, 0), accuracy: 1, date: t0.addingTimeInterval(-daysAgo * 86_400))
    }

    @Test func retention() {
        let all = [0.1, 6, 8, 29, 31].map { reading(daysAgo: $0) }
        #expect(LocationHistory.prune(all, retention: .month, erasedAt: nil, now: t0).count == 4)
        #expect(LocationHistory.prune(all, retention: .week, erasedAt: nil, now: t0).count == 2)
        #expect(LocationHistory.prune(all, retention: .none, erasedAt: nil, now: t0) == [all[0]])
        #expect(LocationHistory.prune(all, retention: .month, erasedAt: t0, now: t0).isEmpty)
        #expect(LocationHistory.prune(all, retention: .none, erasedAt: t0, now: t0).isEmpty)
    }

    @Test func withoutHistoryEachChildKeepsOnlyTheLatest() {
        let kept = LocationHistory.prune([reading(daysAgo: 0.2), reading(daysAgo: 0.1), reading(daysAgo: 0.3, child: "d")],
                                         retention: .none, erasedAt: nil, now: t0)
        #expect(kept.count == 2)
    }
}

@Suite struct SyncTests {
    func place(_ name: String, _ offset: Double) -> Place {
        Place(id: "p", name: name, coordinate: Coordinate(0, 0), updatedAt: t0.addingTimeInterval(offset))
    }

    @Test func theLatestChangeWinsInAnyOrder() throws {
        let old = try SyncRecord(place("old", 0)), new = try SyncRecord(place("new", 1))
        for order in [[old, new], [new, old]] {
            var state = FamilyState()
            order.forEach { state.apply($0) }
            #expect(state.places["p"]?.name == "new")
        }
        #expect(ConflictResolver.winner(local: old, server: new) == new)
        #expect(ConflictResolver.winner(local: new, server: old) == new)
        let tie = try SyncRecord(place("server", 1))
        #expect(ConflictResolver.winner(local: new, server: tie) == tie)
    }

    @Test func deletions() throws {
        var state = FamilyState()
        state.apply(try SyncRecord(place("a", 5)))
        let late = state.apply(.deletion(of: .place, id: "p", at: t0))
        #expect(!late && state.places.count == 1)
        let valid = state.apply(.deletion(of: .place, id: "p", at: t0.addingTimeInterval(6)))
        #expect(valid && state.places.isEmpty)
    }

    @Test func damagedRecordsAreIgnored() {
        var state = FamilyState()
        let changed = state.apply(SyncRecord(id: "p", kind: .place, updatedAt: t0, payload: Data("{}".utf8)))
        #expect(!changed && state.places.isEmpty)
    }

    @Test func outboxKeepsOnlyTheNewestAndSurvivesARace() throws {
        var outbox = Outbox()
        let first = try SyncRecord(place("first", 0)), second = try SyncRecord(place("second", 1))
        outbox.add([first])
        outbox.add([second])
        outbox.add([first])
        #expect(outbox.pending.count == 1)
        outbox.markSent(first)
        #expect(!outbox.isEmpty, "The newer change was not sent yet")
        outbox.markSent(second)
        #expect(outbox.isEmpty)
    }

    @Test func everyKindHasOneOwnerAndStateSurvivesDisk() throws {
        let state = DemoFamily.make(now: t0, calendar: lisbon, language: .english)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = JSONStore(folder: folder)
        try store.save(state, to: "family")
        #expect(store.load(FamilyState.self, from: "family") == state)
        #expect(store.load(FamilyState.self, from: "missing") == nil)
    }

    @Test func removingAChildLeavesNothingBehind() {
        var state = DemoFamily.make(now: t0, calendar: lisbon, language: .english)
        for (kind, id) in state.records(ofChild: DemoFamily.matilde) {
            state.apply(.deletion(of: kind, id: id, at: t0.addingTimeInterval(1e6)))
        }
        let text = String(decoding: try! JSONEncoder().encode(state), as: UTF8.self)
        #expect(state.children.count == 1 && !text.contains("\"childID\":\"\(DemoFamily.matilde)\""))
        #expect(state.answers["demo-request-1"] == nil && state.reports["m1"] == nil)
    }
}

@Suite struct ProtectionTests {
    func device(_ model: Device.Model, _ protection: Device.Protection, silentFor: TimeInterval) -> Device {
        Device(id: "d", childID: "c", name: "", model: model, protection: protection, pairedAt: t0, updatedAt: t0.addingTimeInterval(-silentFor))
    }
    @Test func silenceMeansDifferentThingsOnEachDevice() {
        #expect(ProtectionMonitor.state(of: device(.mac, .active, silentFor: 60), now: t0) == .active)
        #expect(ProtectionMonitor.state(of: device(.mac, .active, silentFor: 1500), now: t0) == .interrupted)
        #expect(ProtectionMonitor.state(of: device(.mac, .resting, silentFor: 1e6), now: t0) == .resting)
        #expect(ProtectionMonitor.state(of: device(.iPhone, .active, silentFor: 1500), now: t0) == .active)
        #expect(ProtectionMonitor.state(of: device(.iPhone, .active, silentFor: 90_000), now: t0) == .interrupted)
        #expect(ProtectionMonitor.state(of: device(.mac, .adminAccount, silentFor: 0), now: t0) == .adminAccount)
    }
}

@Suite struct PINTests {
    @Test func onlyTheRightPINMatches() {
        let record = PINRecord(secret: "2580", rounds: 1_000)
        #expect(record.matches("2580") && !record.matches("2581") && !record.matches(""))
        #expect(PINRecord(secret: "2580", rounds: 1_000).digest != record.digest, "The salt must differ")
        #expect(PINRecord.isValid("1234") && PINRecord.isValid("123456"))
        for bad in ["123", "1234567", "12a4", "١٢٣٤"] { #expect(!PINRecord.isValid(bad)) }
    }

    @Test func waitsGrowWithFailures() {
        var lockout = PINLockout()
        for _ in 0..<3 { lockout.registerFailure(at: t0) }
        #expect(lockout.remaining(at: t0) == 0)
        lockout.registerFailure(at: t0)
        #expect(lockout.remaining(at: t0) == 30 && lockout.remaining(at: t0.addingTimeInterval(31)) == 0)
        lockout.registerFailure(at: t0)
        #expect(lockout.remaining(at: t0) == 60)
        lockout.registerSuccess()
        #expect(lockout.failures == 0 && lockout.remaining(at: t0) == 0)
    }

    @Test func pairingCodes() {
        for _ in 0..<50 { #expect(PairingCode.normalise(PairingCode.make()).count == 6) }
        #expect(PairingCode.normalise(" ab3-k9z ") == "AB3K9Z")
    }
}

@Suite struct ReportTests {
    @Test func aWeekAgainstTheOneBefore() {
        func usage(_ back: Int, _ minutes: Int, device: String = "d") -> Usage {
            Usage(childID: "c", deviceID: device, day: DayKey(lisbon.date(byAdding: .day, value: -back, to: t0)!, calendar: lisbon),
                  total: minutes, byGroup: ["g": minutes / 2], updatedAt: t0)
        }
        let report = WeeklyReport(usage: [usage(0, 60), usage(0, 10, device: "e"), usage(6, 70), usage(7, 100), usage(14, 999)], now: t0, calendar: lisbon)
        #expect(report.total == 140 && report.average == 20 && report.previousTotal == 100 && report.trend == 0.4)
        #expect(report.days.first?.minutes == 70 && report.days.last?.minutes == 70 && report.byGroup["g"] == 70)
        #expect(WeeklyReport(usage: [], now: t0, calendar: lisbon).trend == nil)
    }
}

@Suite @MainActor struct DemoTests {
    let opening = DemoFamily.openingMoment(t0, calendar: lisbon)

    @Test func theSampleFamilyShowsDifferentStates() {
        let state = DemoFamily.make(now: opening, calendar: lisbon, language: .portuguese)
        #expect(state.status(of: DemoFamily.matilde, now: opening, calendar: lisbon)?.state == .free)
        guard case .schedule = state.status(of: DemoFamily.tomas, now: opening, calendar: lisbon)?.state else { Issue.record("Tomás studies"); return }
        #expect(state.pendingRequests(now: opening).count == 2 && state.balance(of: DemoFamily.matilde) == 10)
        #expect(state.places[DemoFamily.home]?.name == "Casa")
    }

    @Test func switchingLanguageGoesThereAndBack() {
        var state = DemoFamily.make(now: opening, calendar: lisbon, language: .english)
        DemoFamily.translated(state, to: .portuguese, now: opening).forEach { state.apply($0) }
        #expect(state.missions["m1"]?.title == "Arrumar o quarto" && state.places[DemoFamily.school]?.name == "Escola")
        DemoFamily.translated(state, to: .english, now: opening).forEach { state.apply($0) }
        #expect(state.missions["m1"]?.title == "Tidy the bedroom")
    }

    @Test func theOtherSideAnswers() async throws {
        let service = DemoSyncService(calendar: lisbon, pace: .milliseconds(5)) { t0 }
        var state = FamilyState()
        service.onEvent = { if case .received(let records) = $0 { records.forEach { state.apply($0) } } }
        service.viewer = .child
        let request = TimeRequest(childID: DemoFamily.matilde, createdAt: t0)
        service.send([try SyncRecord(request)])
        for _ in 0..<200 where state.answers.isEmpty { try await Task.sleep(for: .milliseconds(5)) }
        #expect(state.answers[request.id]?.approvedMinutes == 15 && state.grants.count == 1)
        service.stop()
    }
}

@Suite struct PaletteTests {
    @Test func everyColourPassesAAOnEverySurface() {
        let inks = [Palette.text, Palette.secondaryText, Palette.brand, Palette.trust, Palette.good, Palette.danger] + Tint.allCases.map(Palette.pair)
        for ink in inks {
            for surface in [Palette.background, Palette.surface, Palette.raised] {
                #expect(Palette.contrast(ink.light, surface.light) >= 4.5, "\(String(ink.light, radix: 16)) on \(String(surface.light, radix: 16))")
                #expect(Palette.contrast(ink.dark, surface.dark) >= 4.5, "\(String(ink.dark, radix: 16)) on \(String(surface.dark, radix: 16))")
            }
        }
        for fill in [Palette.brandFill.light, Palette.brandFill.dark, Palette.dangerFill] { #expect(Palette.contrast(Palette.onFill, fill) >= 4.5) }
    }
}
