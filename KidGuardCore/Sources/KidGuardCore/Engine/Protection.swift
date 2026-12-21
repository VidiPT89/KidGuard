import Foundation

public enum ProtectionState: Equatable, Sendable { case active, resting, needsPermission, adminAccount, interrupted }

public enum ProtectionMonitor {
    public static let heartbeat: TimeInterval = 5 * 60

    /// How long a device may stay silent before the parent is warned. A Mac agent reports every few minutes;
    /// iOS decides when an app may run, so silence there means little until a full day goes by.
    public static func patience(for model: Device.Model) -> TimeInterval { model == .mac ? 20 * 60 : 24 * 3600 }

    public static func state(of device: Device, now: Date) -> ProtectionState {
        if device.protection == .resting { return .resting }
        if now.timeIntervalSince(device.updatedAt) > patience(for: device.model) { return .interrupted }
        switch device.protection {
        case .active, .resting: return .active
        case .needsPermission: return .needsPermission
        case .adminAccount: return .adminAccount
        }
    }
}
