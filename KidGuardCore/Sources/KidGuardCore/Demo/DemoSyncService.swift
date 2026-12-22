import Foundation

/// Plays the other side of the family in memory: the parent who answers, the child who walks home.
@MainActor
public final class DemoSyncService: SyncService {
    public var onEvent: ((SyncEvent) -> Void)?

    private let calendar: Calendar
    private let now: () -> Date
    private let pace: Duration
    /// Which side the person exploring is playing. The service plays the other one.
    public var viewer: Role = .parent
    /// The devices of a child, which confirm new rules a moment after they are sent.
    public var devices: ((String) -> [Device])?
    private var walk = Array(DemoFamily.walkHome)
    private var tasks: [Task<Void, Never>] = []

    public init(calendar: Calendar, pace: Duration = .seconds(4), now: @escaping () -> Date) {
        self.calendar = calendar; self.pace = pace; self.now = now
    }

    public func start() async {
        onEvent?(.finished(now()))
        run { [weak self, pace] in
            while !Task.isCancelled {
                try? await Task.sleep(for: pace)
                guard !Task.isCancelled, let self, self.step() else { return }
            }
        }
    }

    public func stop() {
        tasks.forEach { $0.cancel() }
        tasks = []
    }

    public func refresh() async { onEvent?(.finished(now())) }

    public func send(_ records: [SyncRecord]) {
        onEvent?(.finished(now()))
        for record in records {
            guard let payload = record.payload else { continue }
            switch record.kind {
            case .child where viewer == .parent:
                let child = record.id, version = record.updatedAt
                reply { [weak self] in
                    guard let self else { return }
                    for var device in self.devices?(child) ?? [] where (device.rulesVersion ?? .distantPast) < version {
                        device.rulesVersion = version
                        device.updatedAt = self.now()
                        self.emit(device)
                    }
                }
            case .request where viewer == .child:
                guard let request = try? JSONDecoder().decode(TimeRequest.self, from: payload) else { continue }
                reply { [weak self] in
                    guard let self else { return }
                    let date = self.now()
                    if request.asksReview == true {
                        self.emit(Answer(requestID: request.id, approvedMinutes: nil, updatedAt: date))
                        return
                    }
                    self.emit(Answer(requestID: request.id, approvedMinutes: request.minutes ?? 15, updatedAt: date))
                    self.emit(Grant(childID: request.childID, day: DayKey(date, calendar: self.calendar), minutes: request.minutes ?? 15,
                                    groupID: request.groupID, createdAt: date))
                }
            case .locationAsk where viewer == .parent:
                let child = record.id
                reply { [weak self] in
                    guard let self else { return }
                    let point = child == DemoFamily.matilde ? (self.walk.first ?? DemoFamily.homePoint) : DemoFamily.homePoint
                    self.emit(Reading(childID: child, coordinate: point, accuracy: 6, date: self.now()))
                }
            default: break
            }
        }
    }

    /// Approves a mission a moment after the child marks it as done.
    public func approveSoon(_ mission: Mission) {
        guard viewer == .child else { return }
        reply { [weak self] in
            guard let self else { return }
            var approved = mission
            approved.verdict = .approved
            approved.decidedAt = self.now()
            approved.updatedAt = self.now()
            self.emit(approved)
            if let next = MissionBoard.next(after: mission, now: self.now(), calendar: .current) { self.emit(next) }
        }
    }

    private func reply(_ action: @escaping @MainActor () -> Void) {
        run { [pace] in
            try? await Task.sleep(for: pace)
            if !Task.isCancelled { action() }
        }
    }

    private func run(_ work: @escaping @MainActor () async -> Void) { tasks.append(Task { await work() }) }

    /// One step of the walk home. Returns false on arrival.
    private func step() -> Bool {
        guard !walk.isEmpty else { return false }
        let point = walk.removeFirst()
        emit(Reading(childID: DemoFamily.matilde, coordinate: point, accuracy: 9, date: now()))
        return !walk.isEmpty
    }

    private func emit<T: Syncable>(_ value: T) {
        if let record = try? SyncRecord(value) { onEvent?(.received([record])) }
    }
}
