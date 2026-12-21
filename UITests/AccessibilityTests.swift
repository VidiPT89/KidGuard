import XCTest

/// The system's own accessibility audit, on every screen of the demo.
@MainActor
final class AccessibilityTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws { continueAfterFailure = true }
    override func tearDown() async throws { app?.terminate() }

    private func audit(_ arguments: String..., demo: Bool = true, appearance: String = "light") throws {
        app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-language", "en", "-appearance", appearance] + (demo ? ["-demo"] : []) + arguments
        #if os(macOS)
        app.launchArguments += ["-NSTreatUnknownArgumentsAsOpen", "NO"]
        #endif
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: demo ? "demo-banner" : "role-demo").firstMatch.waitForExistence(timeout: 40))
        // Contrast is left out because the audit also flags black on white here; the palette's tests measure every pair instead.
        #if os(iOS)
        let types: XCUIAccessibilityAuditType = [.hitRegion, .sufficientElementDescription, .trait]
        #else
        let types: XCUIAccessibilityAuditType = [.sufficientElementDescription]
        #endif
        let window = app.windows.firstMatch.frame
        try app.performAccessibilityAudit(for: types) { issue in
            print("AUDIT", issue.compactDescription, issue.element.map { "\($0.elementType.rawValue) \($0.label) \($0.frame)" } ?? "-")
            guard let element = issue.element else { return false }
            // The link the system puts on its maps, and the empty container of the background, which VoiceOver skips.
            return element.label == "Legal" || (element.elementType == .other && element.label.isEmpty && element.frame == window)
        }
    }

    func testWelcome() throws { try audit(demo: false) }
    func testHome() throws { try audit("-screen", "home") }
    func testTime() throws { try audit("-screen", "time") }
    func testApps() throws { try audit("-screen", "apps") }
    func testMap() throws { try audit("-screen", "map") }
    func testMissions() throws { try audit("-screen", "missions") }
    func testRequests() throws { try audit("-screen", "requests") }
    func testActivity() throws { try audit("-screen", "activity") }
    func testReport() throws { try audit("-screen", "report") }
    func testSettings() throws { try audit("-screen", "settings") }
    func testChild() throws { try audit("-child", "demo-matilde") }
    func testHomeInTheDark() throws { try audit("-screen", "home", appearance: "dark") }
    func testChildInTheDark() throws { try audit("-child", "demo-matilde", appearance: "dark") }
}
