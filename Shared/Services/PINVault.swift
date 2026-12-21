import Foundation
import KidGuardCore
import LocalAuthentication
import Security

/// Keeps the PIN digest and the count of failed attempts in the Keychain, on this device only.
@MainActor
final class PINVault {
    private let account: String
    private let isVolatile: Bool
    private var memory: [String: Data] = [:]

    init(isVolatile: Bool) {
        self.isVolatile = isVolatile
        account = "parent-pin"
    }

    var record: PINRecord? {
        get { read("digest") }
        set { write(newValue, "digest") }
    }

    private(set) var lockout: PINLockout {
        get { read("lockout") ?? PINLockout() }
        set { write(newValue, "lockout") }
    }

    enum Outcome: Equatable { case accepted, wrong, locked(TimeInterval) }

    func check(_ pin: String, now: Date = Date()) async -> Outcome {
        let wait = lockout.remaining(at: now)
        if wait > 0 { return .locked(wait) }
        guard let record else { return .wrong }
        // The derivation is slow on purpose, so it stays off the main thread.
        if await Task.detached(operation: { record.matches(pin) }).value {
            lockout.registerSuccess()
            return .accepted
        }
        lockout.registerFailure(at: now)
        let penalty = lockout.remaining(at: now)
        return penalty > 0 ? .locked(penalty) : .wrong
    }

    static var biometryName: String? {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return nil }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        default: return nil
        }
    }

    func biometricCheck(reason: String) async -> Bool {
        let context = LAContext()
        context.localizedFallbackTitle = ""
        return (try? await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)) ?? false
    }

    func erase() {
        record = nil
        write(PINLockout?.none, "lockout")
    }

    // MARK: Keychain

    private func query(_ item: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "dev.ividi.KidGuard", kSecAttrAccount as String: "\(account).\(item)"]
    }

    private func read<T: Decodable>(_ item: String) -> T? {
        if isVolatile { return memory[item].flatMap { try? JSONDecoder().decode(T.self, from: $0) } }
        var search = query(item)
        search[kSecReturnData as String] = true
        var found: CFTypeRef?
        guard SecItemCopyMatching(search as CFDictionary, &found) == errSecSuccess, let data = found as? Data else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func write<T: Encodable>(_ value: T?, _ item: String) {
        let data = value.flatMap { try? JSONEncoder().encode($0) }
        if isVolatile { memory[item] = data; return }
        guard let data else { SecItemDelete(query(item) as CFDictionary); return }
        let change = [kSecValueData as String: data]
        if SecItemUpdate(query(item) as CFDictionary, change as CFDictionary) == errSecItemNotFound {
            var new = query(item)
            new[kSecValueData as String] = data
            new[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(new as CFDictionary, nil)
        }
    }
}
