import CloudKit
import SwiftUI

@main
struct KidGuardApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var router = Router()
    @State private var intro = IntroStage(isPlaying: !LaunchOptions.uiTesting)

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(AppDelegate.model)
                .environment(router)
                .environment(intro)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// Created at launch rather than with the window: iOS also starts the app in the background for a location or a push.
    @MainActor static let model = AppModel { ScreenTimeEnforcer() }

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        _ = Self.model
        _ = Notifier.shared
        if Self.model.canUseRealServices { application.registerForRemoteNotifications() }
        return true
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification info: [AnyHashable: Any]) async -> UIBackgroundFetchResult {
        await Self.model.refresh()
        return .newData
    }

    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// Receives the family invitation when it is opened from another app.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        if let metadata = options.cloudKitShareMetadata { AppDelegate.model.join(metadata) }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        AppDelegate.model.join(metadata)
    }
}
