import Foundation
import KidGuardCore
import ManagedSettings
import UserNotifications

/// Handles the buttons of the block screen.
final class ShieldActionExtension: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, completionHandler) { [chosen = ScreenTimeRules.selections] in chosen[$0]?.applicationTokens.contains(application) == true }
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, completionHandler) { [chosen = ScreenTimeRules.selections] in chosen[$0]?.webDomainTokens.contains(webDomain) == true }
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken, completionHandler: @escaping (ShieldActionResponse) -> Void) {
        respond(to: action, completionHandler) { [chosen = ScreenTimeRules.selections] in chosen[$0]?.categoryTokens.contains(category) == true }
    }

    private func respond(to action: ShieldAction, _ finish: (ShieldActionResponse) -> Void, belongs: (String) -> Bool) {
        guard action == .secondaryButtonPressed, let input = ScreenTimeRules.input else { finish(.close); return }
        let status = ScreenTimeRules.status()
        // With everything blocked the request is for time in general; otherwise it is for the app's group.
        let group = status?.isBlocked == true ? nil : status?.groups.first { $0.isBlocked && belongs($0.id) }?.id
        if let record = try? SyncRecord(TimeRequest(childID: input.childID, groupID: group, createdAt: Date())) { SharedContainer.leave(record) }

        if #available(iOS 26.5, *) {
            finish(.openParentalControlsApp)
            return
        }
        // Older systems cannot open the app from here, and only the app can reach iCloud.
        let content = UNMutableNotificationContent()
        content.title = SharedContainer.strings("block.request.title")
        content.body = SharedContainer.strings("block.request.body")
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "shield-request", content: content, trigger: nil))
        finish(.defer)
    }
}
