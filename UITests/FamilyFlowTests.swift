import XCTest

/// The flows that must never break, on the made-up family of the demo.
@MainActor
final class FamilyFlowTests: XCTestCase {
    /// Generous, because shared CI machines are slow. It only costs time when something is missing.
    private static let patience: TimeInterval = 40
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        #if os(iOS)
        XCUIDevice.shared.orientation = .portrait
        #endif
    }

    override func tearDown() async throws { app?.terminate() }

    private func launch(demo: Bool = true, _ extra: String...) {
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-language", "en", "-appearance", "light"] + (demo ? ["-demo"] : []) + extra
        #if os(macOS)
        // Otherwise AppKit takes "en" for a document to open and shows no window.
        app.launchArguments += ["-NSTreatUnknownArgumentsAsOpen", "NO"]
        #endif
        app.launch()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }

    private func text(_ value: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR title == %@ OR value == %@", value, value, value)).firstMatch
    }

    /// Long lists only create what is near the screen.
    private func reveal(_ element: XCUIElement) {
        #if os(iOS)
        expect(self.element("demo-banner"))
        for _ in 0..<12 where !element.exists || !element.isHittable { app.swipeUp() }
        #endif
    }

    private func press(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: Self.patience), "missing: \(element)", file: file, line: line)
        #if os(iOS)
        for _ in 0..<6 where !element.isHittable { app.swipeUp() }
        element.tap()
        #else
        element.click()
        #endif
    }

    private func expect(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: Self.patience), "missing: \(element)", file: file, line: line)
    }

    func testRoleChoiceLeadsToTheParentSetup() {
        launch(demo: false)
        press(element("role-parent"))
        expect(text("Choose a parent PIN"))
    }

    func testRoleChoiceLeadsToJoiningTheFamily() {
        launch(demo: false)
        press(element("role-child"))
        expect(text("Join the family"))
    }

    func testDemoStartsFromTheWelcomeScreen() {
        launch(demo: false)
        press(element("role-demo"))
        expect(element("demo-banner"))
    }

    func testLanguageChangesInPlace() {
        launch("-screen", "settings")
        press(element("language"))
        // Long enough for new data to arrive with the menu open, which must not stop it from answering.
        Thread.sleep(forTimeInterval: 6)
        press(text("Português (PT-PT)"))
        expect(text("Definições"))
    }

    func testAppearanceChangesInPlace() {
        launch("-screen", "settings")
        expect(element("appearance"))
        let dark = element("appearance").descendants(matching: .any).matching(NSPredicate(format: "label == 'Dark' OR title == 'Dark'")).firstMatch
        press(dark)
        let chosen = NSPredicate(format: "isSelected == true OR value == 1 OR value == '1'")
        expectation(for: chosen, evaluatedWith: dark)
        waitForExpectations(timeout: Self.patience)
    }

    func testPausingAndResumingAChild() {
        launch()
        press(element("pause-demo-matilde"))
        press(text("For 30 minutes"))
        press(element("resume-demo-matilde"))
        expect(element("pause-demo-matilde"))
    }

    func testApprovingARequest() {
        launch("-screen", "requests")
        let approve = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'approve-30-'"))
        XCTAssertTrue(approve.firstMatch.waitForExistence(timeout: Self.patience))
        let before = approve.count
        press(approve.firstMatch)
        expectation(for: NSPredicate(format: "count == %d", before - 1), evaluatedWith: approve)
        waitForExpectations(timeout: Self.patience)
    }

    func testCreatingAPlace() {
        launch("-screen", "map")
        press(element("add-place"))
        let name = element("place-name")
        press(name)
        name.typeText("Swimming")
        press(element("place-save"))
        expect(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Swimming'")).firstMatch)
    }

    func testChildAsksForTime() {
        launch("-child", "demo-tomas")
        press(element("ask-time"))
        press(element("ask-send"))
        // The demo's parent answers a moment later. Nothing else was answered for Tomás today.
        expect(element("request-answered"))
    }

    func testTheChildCanCancelARequest() {
        launch("-child", "demo-matilde")
        let cancel = element("cancel-request")
        press(cancel)
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: cancel)
        waitForExpectations(timeout: Self.patience)
    }

    func testAWrongPINChangesNothing() {
        launch("-screen", "settings")
        press(app.buttons["Change PIN"].firstMatch)
        let field = element("pin-field")
        press(field)
        field.typeText("0000")
        press(element("pin-continue"))
        expect(text("Wrong PIN."))
        XCTAssertTrue(element("pin-field").exists)
    }

    func testAChangeWaitsForTheDeviceToConfirm() {
        launch()
        press(element("pause-demo-matilde"))
        press(text("For 30 minutes"))
        let waiting = element("rules-waiting-demo-matilde")
        expect(waiting)
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: waiting)
        waitForExpectations(timeout: Self.patience)
    }

    func testSOSNeedsTwoFullSeconds() {
        launch("-child", "demo-matilde")
        let sos = element("sos")
        XCTAssertTrue(sos.waitForExistence(timeout: Self.patience))
        hold(sos, for: 0.7)
        XCTAssertNotEqual(sos.value as? String, "Your parents were alerted")
        hold(sos, for: 2.6)
        expectation(for: NSPredicate(format: "value == 'Your parents were alerted'"), evaluatedWith: sos)
        waitForExpectations(timeout: 3)
    }

    private func hold(_ element: XCUIElement, for seconds: TimeInterval) {
        #if os(iOS)
        element.press(forDuration: seconds)
        #else
        element.click(forDuration: seconds, thenDragTo: element)
        #endif
    }

    func testTheChildCanAlwaysSeeWhatIsShared() {
        launch("-child", "demo-matilde")
        press(element("what-is-shared"))
        expect(text("Your messages"))
    }

    func testBlockingAGroupForAnHour() {
        launch("-screen", "apps")
        press(element("block-m-games"))
        press(text("For 1 hour"))
        press(element("unblock-m-games"))
        expect(element("block-m-games"))
    }

    func testTheChildCanTalkAboutARule() {
        launch("-child", "demo-matilde")
        press(element("ask-review"))
        let field = element("review-text")
        press(field)
        field.typeText("My homework is online")
        press(element("review-send"))
        expect(element("request-answered"))
    }

    func testAddingATrustedContact() {
        launch("-screen", "settings")
        let phone = element("contact-phone")
        reveal(phone)
        press(phone)
        phone.typeText("912345678")
        // The name last: its keyboard has a return key, so nothing covers the button.
        let name = element("contact-name")
        press(name)
        name.typeText("Uncle Ze\n")
        press(element("contact-add"))
        expect(text("Remove Uncle Ze"))
    }

    func testTheInvitationForAnotherParentOpens() {
        launch("-screen", "settings")
        let button = element("invite-guardian")
        reveal(button)
        press(button)
        // Only the sheet has it; its message is read as one sentence, so it cannot be matched on every system.
        expect(app.buttons["Done"].firstMatch)
    }

    func testAnotherParentCanJoin() {
        launch(demo: false)
        press(element("role-guardian"))
        expect(text("Join the family"))
    }

    func testPausingEveryone() {
        launch()
        press(element("pause-everyone"))
        press(text("For 30 minutes"))
        expect(element("resume-demo-matilde"))
        expect(element("resume-demo-tomas"))
        press(element("resume-everyone"))
        expect(element("pause-everyone"))
    }

    func testDeletingAPlaceAsksFirst() {
        launch("-screen", "map")
        press(element("add-place"))
        let name = element("place-name")
        press(name)
        name.typeText("Swimming")
        press(element("place-save"))
        let place = element("place-Swimming")
        press(place)
        let delete = element("place-delete")
        #if os(iOS)
        // The button is at the end of the form, which only creates what is near the screen.
        for _ in 0..<4 where !delete.exists { app.swipeUp() }
        #endif
        press(delete)
        press(element("confirm-delete"))
        expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: place)
        waitForExpectations(timeout: Self.patience)
    }

    func testKeepingLessHistoryNeedsThePIN() {
        launch("-screen", "settings")
        let picker = element("retention")
        reveal(picker)
        press(picker)
        press(text("Do not keep"))
        expect(element("pin-field"))
    }

    func testChangingAScheduleJustForToday() {
        launch("-screen", "time")
        let change = element("today-m-bed")
        reveal(change)
        press(change)
        press(text("Not today"))
        press(element("today-save"))
        let label = element("today-label-m-bed")
        reveal(label)
        expect(label)
        // The line is read together with the rest of the schedule's row.
        XCTAssertTrue(label.label.contains("Not today"), label.label)
    }

    func testARepeatingMissionComesBackTomorrow() {
        launch("-screen", "missions")
        press(element("approve-m1"))
        // The approved copy and the next day's one: "Back: Tomorrow" on the new one.
        let next = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Back: Tomorrow")).firstMatch
        reveal(next)
        expect(next)
    }
}
