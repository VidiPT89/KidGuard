import FamilyControls
import Foundation
import KidGuardCore

/// Hands the rules to Screen Time and brings back what the extensions counted.
@MainActor
final class ScreenTimeEnforcer: Enforcer {
    var onUsage: ((Int, [String: Int]) -> Void)?
    var onEvent: ((Event.Topic, String) -> Void)?
    var onWarning: ((TimeWarning) -> Void)?
    var onProtectionChange: (() -> Void)?
    let installedApps: [InstalledApp] = []

    var protection: Device.Protection {
        AuthorizationCenter.shared.authorizationStatus == .notDetermined || AuthorizationCenter.shared.authorizationStatus == .denied ? .needsPermission : .active
    }

    /// A parent has to approve this on the child's device, with the parent's Apple Account.
    func authorize() async throws {
        try await AuthorizationCenter.shared.requestAuthorization(for: .child)
        onProtectionChange?()
    }

    func apply(_ input: EnforcementInput) {
        guard protection == .active else { return }
        try? ScreenTimeRules.install(input)
        let counted = ScreenTimeRules.usage()
        onUsage?(counted.total, counted.byGroup)
    }

    func stop() { ScreenTimeRules.clear() }
}
