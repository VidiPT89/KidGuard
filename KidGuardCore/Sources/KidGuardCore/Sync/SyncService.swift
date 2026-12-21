import Foundation

/// The form every shared value travels in.
public struct SyncRecord: Codable, Hashable, Sendable {
    public var id: String
    public var kind: RecordKind
    public var updatedAt: Date
    /// Nil marks a deletion.
    public var payload: Data?

    /// Unique across kinds: an answer and its request share an identifier.
    public var name: String { "\(kind.rawValue).\(id)" }

    public init(id: String, kind: RecordKind, updatedAt: Date, payload: Data?) {
        self.id = id; self.kind = kind; self.updatedAt = updatedAt; self.payload = payload
    }

    public init<T: Syncable>(_ value: T) throws {
        self.init(id: value.id, kind: T.kind, updatedAt: value.updatedAt, payload: try JSONEncoder().encode(value))
    }

    public static func deletion(of kind: RecordKind, id: String, at date: Date) -> SyncRecord {
        SyncRecord(id: id, kind: kind, updatedAt: date, payload: nil)
    }
}

public enum ConflictResolver {
    /// The most recent change wins. Equal dates keep what the server already has, so every device agrees.
    public static func winner(local: SyncRecord, server: SyncRecord) -> SyncRecord {
        local.updatedAt > server.updatedAt ? local : server
    }
}

public enum SyncStatus: Equatable, Sendable {
    case idle, syncing, offline, noAccount, unavailable
    case failed(String)
}

public enum SyncEvent: Sendable {
    case received([SyncRecord])
    case status(SyncStatus)
    case finished(Date)
}

@MainActor
public protocol SyncService: AnyObject {
    var onEvent: ((SyncEvent) -> Void)? { get set }
    func start() async
    func stop()
    func send(_ records: [SyncRecord])
    func refresh() async
}

/// Changes waiting for the network. A newer change to the same record replaces the older one.
public struct Outbox: Codable, Hashable, Sendable {
    public private(set) var pending: [String: SyncRecord] = [:]
    public init() {}

    public var isEmpty: Bool { pending.isEmpty }

    public mutating func add(_ records: [SyncRecord]) {
        for record in records where record.updatedAt >= (pending[record.name]?.updatedAt ?? .distantPast) {
            pending[record.name] = record
        }
    }

    /// Only clears what was really sent: a change made while sending stays in the queue.
    public mutating func markSent(_ record: SyncRecord) {
        if let waiting = pending[record.name], waiting.updatedAt <= record.updatedAt { pending[record.name] = nil }
    }

    public mutating func drop(name: String) { pending[name] = nil }
}
