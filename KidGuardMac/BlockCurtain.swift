import AppKit
import KidGuardCore
import SwiftUI

/// Borderless windows refuse the keyboard unless told otherwise, and the request form needs it.
private final class CurtainWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// A window over everything on every screen, for as long as the rules say so.
@MainActor
final class BlockCurtain {
    private var windows: [CurtainWindow] = []
    private var note: NSPanel?
    private var shown: RuleStatus.State?
    private var screens: [CGRect] = []

    var isDown: Bool { !windows.isEmpty }

    func lower(status: RuleStatus, allowed: [String]) {
        let frames = NSScreen.screens.map(\.frame)
        if isDown, shown == status.state, frames == screens {
            windows.forEach { $0.orderFrontRegardless() }
            return
        }
        lift()
        guard let model = MacAppDelegate.model else { return }
        shown = status.state
        screens = frames
        windows = NSScreen.screens.enumerated().map { index, screen in
            let window = CurtainWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = .screenSaver
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            window.isMovable = false
            window.contentView = NSHostingView(rootView: BlockScreen(state: status.state, isMain: index == 0, allowedApps: allowed)
                .environment(model).preferredColorScheme(Preferences.shared.appearance.scheme))
            window.setFrame(screen.frame, display: true)
            window.orderFrontRegardless()
            return window
        }
        NSApp.activate(ignoringOtherApps: true)
        NSApp.presentationOptions = [.hideDock, .hideMenuBar, .disableProcessSwitching, .disableHideApplication, .disableForceQuit]
        windows.first?.makeKeyAndOrderFront(nil)
        Feedback.play(.lock)
    }

    func lift() {
        guard isDown else { return }
        windows.forEach { $0.close() }
        windows = []
        shown = nil
        NSApp.presentationOptions = []
    }

    /// Says why an app was just hidden.
    func explain(app: String, group: GroupStatus) {
        guard let model = MacAppDelegate.model else { return }
        note?.close()
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 420, height: 380), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.titlebarAppearsTransparent = true
        panel.level = .floating
        panel.contentView = NSHostingView(rootView: BlockedAppNote(app: app, status: group) { [weak panel] in panel?.close() }
            .environment(model).preferredColorScheme(Preferences.shared.appearance.scheme))
        panel.center()
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        note = panel
    }
}
