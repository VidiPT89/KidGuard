import Foundation
import KidGuardCore

/// Applies the rules on the child's device: Screen Time on iPhone and iPad, the agent on a Mac.
@MainActor
protocol Enforcer: AnyObject {
    var protection: Device.Protection { get }
    /// Total minutes and minutes per group used today on this device.
    var onUsage: ((Int, [String: Int]) -> Void)? { get set }
    var onEvent: ((Event.Topic, String) -> Void)? { get set }
    /// Only on a Mac. Elsewhere the monitor extension warns the child, even with the app closed.
    var onWarning: ((TimeWarning) -> Void)? { get set }
    var onProtectionChange: (() -> Void)? { get set }
    var installedApps: [InstalledApp] { get }
    func authorize() async throws
    func apply(_ input: EnforcementInput)
    func stop()
}

/// Stands in for the real thing in Demo mode: the interface reacts, the device is left alone.
@MainActor
final class DemoEnforcer: Enforcer {
    let protection = Device.Protection.active
    var onUsage: ((Int, [String: Int]) -> Void)?
    var onEvent: ((Event.Topic, String) -> Void)?
    var onWarning: ((TimeWarning) -> Void)?
    var onProtectionChange: (() -> Void)?
    let installedApps: [InstalledApp] = []
    func authorize() async throws {}
    func apply(_ input: EnforcementInput) {}
    func stop() {}
}
