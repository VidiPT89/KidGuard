import KidGuardCore
import UserNotifications

@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    /// Where a tapped notification leads; kept until the window is ready when the tap launched the app.
    private var pending: (Destination, String?)?
    private var open: ((Destination, String?) -> Void)?

    /// Answers a request from the alert itself: the request's identifier and the minutes given, or nil to decline.
    var onAnswer: ((String, Int?) async -> Void)?
    private static let requestCategory = "request"
    nonisolated private static let answers: [String: Int?] = ["grant15": 15, "grant30": 30, "decline": nil]

    override private init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        registerActions()
    }

    /// The buttons under a request. Set again when the language changes.
    func registerActions() {
        // The phone must be unlocked first, so nobody answers from the lock screen.
        let actions = [
            UNNotificationAction(identifier: "grant15", title: t("notify.action.give", Strings.duration(15)), options: [.authenticationRequired]),
            UNNotificationAction(identifier: "grant30", title: t("notify.action.give", Strings.duration(30)), options: [.authenticationRequired]),
            UNNotificationAction(identifier: "decline", title: t("request.decline"), options: [.authenticationRequired, .destructive]),
        ]
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: Self.requestCategory, actions: actions, intentIdentifiers: []),
        ])
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    func isAuthorized() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized
    }

    func post(id: String, title: String, body: String, isUrgent: Bool = false, opens screen: Destination? = nil, child: String? = nil,
              answers request: String? = nil) {
        let content = UNMutableNotificationContent()
        if let screen { content.userInfo = ["screen": screen.rawValue, "child": child ?? ""] }
        if let request {
            content.categoryIdentifier = Self.requestCategory
            content.userInfo["request"] = request
        }
        content.title = title
        content.body = body
        content.sound = .default
        content.interruptionLevel = isUrgent ? .timeSensitive : .active
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    /// The window says how to show a screen; a tap that came first is replayed now.
    func attach(_ open: @escaping (Destination, String?) -> Void) {
        self.open = open
        if let (screen, child) = pending {
            pending = nil
            open(screen, child)
        }
    }

    private func give(_ request: String, _ minutes: Int?) async { await onAnswer?(request, minutes) }

    private func show(_ screen: Destination, child: String?) {
        if let open { open(screen, child) } else { pending = (screen, child) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        if let answer = Self.answers[response.actionIdentifier], let request = info["request"] as? String {
            await give(request, answer)
            return
        }
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier,
              let screen = (info["screen"] as? String).flatMap(Destination.init) else { return }
        let child = (info["child"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        await MainActor.run { show(screen, child: child) }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }
}
