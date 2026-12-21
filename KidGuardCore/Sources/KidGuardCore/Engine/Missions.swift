import Foundation

public enum MissionState: String, Sendable { case open, waiting, approved, returned }

public enum MissionBoard {
    /// A returned mission can be done again: only a report newer than the verdict counts.
    public static func state(of mission: Mission, report: MissionReport?) -> MissionState {
        if mission.verdict == .approved { return .approved }
        if let report, report.updatedAt > (mission.decidedAt ?? .distantPast) { return .waiting }
        return mission.verdict == .returned ? .returned : .open
    }

    /// Redemptions that the approved missions can actually pay for, oldest first.
    public static func honoured(_ redemptions: [Redemption], missions: [Mission]) -> [Redemption] {
        var balance = missions.filter { $0.verdict == .approved }.reduce(0) { $0 + $1.minutes }
        return redemptions.sorted { ($0.updatedAt, $0.id) < ($1.updatedAt, $1.id) }.filter { item in
            guard item.minutes > 0, item.minutes <= balance else { return false }
            balance -= item.minutes
            return true
        }
    }

    public static func balance(missions: [Mission], redemptions: [Redemption]) -> Int {
        let earned = missions.filter { $0.verdict == .approved }.reduce(0) { $0 + $1.minutes }
        return earned - honoured(redemptions, missions: missions).reduce(0) { $0 + $1.minutes }
    }
}

public enum RequestState: Equatable, Sendable {
    case pending, approved(minutes: Int), declined(message: String), expired

    /// A request nobody answered stops waiting after half a day.
    public static let lifetime: TimeInterval = 12 * 3600

    public static func of(_ request: TimeRequest, answer: Answer?, now: Date) -> RequestState {
        if let answer {
            return answer.approvedMinutes.map { .approved(minutes: $0) } ?? .declined(message: answer.message)
        }
        return now.timeIntervalSince(request.createdAt) > lifetime ? .expired : .pending
    }
}
