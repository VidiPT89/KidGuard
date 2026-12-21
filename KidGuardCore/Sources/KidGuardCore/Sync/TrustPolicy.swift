/// Decides whose changes count. Everyone in the share can technically write anything, so each device checks for itself.
public struct TrustPolicy: Codable, Hashable, Sendable {
    /// The account that created the family.
    public var owner: String
    /// Accounts of the other adults, as told by the owner.
    public var adults: Set<String>

    public init(owner: String, adults: Set<String> = []) { self.owner = owner; self.adults = adults }

    /// `author` is the account iCloud says made the change.
    public func accepts(_ kind: RecordKind, from author: String) -> Bool {
        if kind.owner == .child || author == owner { return true }
        // Being trusted does not include choosing who else is.
        return kind != .trust && adults.contains(author)
    }
}
