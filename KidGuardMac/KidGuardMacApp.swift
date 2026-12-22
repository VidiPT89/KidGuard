import AppKit
import CloudKit
import KidGuardCore
import SwiftUI

@main
struct KidGuardMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate
    @State private var router = Router()
    @State private var intro = IntroStage(isPlaying: !LaunchOptions.uiTesting)
    @State private var model = MacAppDelegate.makeModel()

    var body: some Scene {
        Window("KidGuard", id: "main") {
            RootView()
                .environment(model)
                .environment(router)
                .environment(intro)
                .frame(minWidth: 820, minHeight: 600)
                .modifier(QuitGuard())
        }
        .defaultSize(width: 1120, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .appSettings) {
                Button(t("nav.settings") + "…") { router.open(.settings) }.keyboardShortcut(",").disabled(model.stage != .parent)
            }
            CommandMenu(t("menu.go")) {
                ForEach(Array(Destination.allCases.dropLast().enumerated()), id: \.element) { index, item in
                    Button(item.title) { router.open(item) }.keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
                .disabled(model.stage != .parent)
                Divider()
                Button(t("common.refresh")) { Task { await model.refresh() } }.keyboardShortcut("r")
            }
        }

        MenuBarExtra {
            MenuBarPanel().environment(model).environment(router)
                .environment(\.locale, model.preferences.language.locale)
                .preferredColorScheme(model.preferences.appearance.scheme)
        } label: {
            Image(systemName: model.pendingRequests.isEmpty ? "shield.fill" : "exclamationmark.shield.fill").accessibilityLabel("KidGuard")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    private(set) static var model: AppModel?
    /// Set once a parent typed the PIN, or when the Mac itself is shutting down.
    static var mayQuit = false
    static let quitRequested = Notification.Name("KidGuardQuitRequested")

    static func makeModel() -> AppModel {
        if let model { return model }
        let model = AppModel { MacEnforcer.shared }
        self.model = model
        return model
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = Notifier.shared
        if Self.model?.canUseRealServices == true { NSApp.registerForRemoteNotifications() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willPowerOffNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                MacAppDelegate.mayQuit = true
                // Another app can still cancel the log out, or hold it with a question about unsaved work.
                // Alive five minutes later, KidGuard takes it as cancelled.
                Task {
                    try? await Task.sleep(for: .seconds(300))
                    MacAppDelegate.mayQuit = false
                }
            }
        }
    }

    func application(_ application: NSApplication, didReceiveRemoteNotification userInfo: [String: Any]) {
        Task { await Self.model?.refresh() }
    }

    func application(_ application: NSApplication, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) { Self.model?.join(metadata) }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model = Self.model, model.stage == .child, !model.isDemo, !Self.mayQuit else { return .terminateNow }
        NotificationCenter.default.post(name: Self.quitRequested, object: nil)
        return .terminateCancel
    }
}

/// On a child's Mac, quitting needs the parent PIN.
private struct QuitGuard: ViewModifier {
    @State private var asksForPIN = false
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: MacAppDelegate.quitRequested)) { _ in asksForPIN = true }
            .pinPrompt(isPresented: $asksForPIN) {
                MacAppDelegate.mayQuit = true
                NSApp.terminate(nil)
            }
    }
}
