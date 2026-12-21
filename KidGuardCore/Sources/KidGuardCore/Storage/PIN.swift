import CommonCrypto
import Foundation

/// A salted PBKDF2 digest. The digits themselves are never stored.
public struct PINRecord: Codable, Hashable, Sendable {
    public var salt: Data
    public var digest: Data
    public var rounds: Int

    public static func isValid(_ pin: String) -> Bool {
        (4...6).contains(pin.count) && pin.allSatisfy { $0.isASCII && $0.isNumber }
    }

    public init(secret: String, rounds: Int = 210_000) {
        var generator = SystemRandomNumberGenerator()
        salt = Data((0..<16).map { _ in UInt8.random(in: .min ... .max, using: &generator) })
        self.rounds = rounds
        digest = Self.derive(secret, salt: salt, rounds: rounds)
    }

    public func matches(_ secret: String) -> Bool {
        let other = Self.derive(secret, salt: salt, rounds: rounds)
        guard other.count == digest.count else { return false }
        return zip(other, digest).reduce(0) { $0 | ($1.0 ^ $1.1) } == 0
    }

    private static func derive(_ secret: String, salt: Data, rounds: Int) -> Data {
        var output = [UInt8](repeating: 0, count: 32)
        let status = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), secret, secret.utf8.count, [UInt8](salt), salt.count,
                                          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds), &output, output.count)
        precondition(status == kCCSuccess, "Key derivation failed")
        return Data(output)
    }
}

/// Counts wrong attempts and makes each new one wait longer.
public struct PINLockout: Codable, Hashable, Sendable {
    public private(set) var failures = 0
    public private(set) var lockedUntil: Date?

    public init() {}

    public static func wait(afterFailures failures: Int) -> TimeInterval {
        switch failures {
        case ..<4: 0
        case 4: 30
        case 5: 60
        case 6: 5 * 60
        case 7: 15 * 60
        default: 60 * 60
        }
    }

    public func remaining(at now: Date) -> TimeInterval { max(0, lockedUntil?.timeIntervalSince(now) ?? 0) }

    public mutating func registerFailure(at now: Date) {
        failures += 1
        let wait = Self.wait(afterFailures: failures)
        lockedUntil = wait > 0 ? now.addingTimeInterval(wait) : nil
    }

    public mutating func registerSuccess() { self = PINLockout() }
}

public enum PairingCode {
    /// No characters that look alike: 0/O, 1/I/L.
    static let alphabet = Array("23456789ABCDEFGHJKMNPQRSTUVWXYZ")

    public static func make() -> String { String((0..<6).map { _ in alphabet.randomElement() ?? "2" }) }

    public static func normalise(_ text: String) -> String {
        String(text.uppercased().filter { alphabet.contains($0) }.prefix(6))
    }
}
