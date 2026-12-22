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

    /// The copy that comes back once a repeating mission is approved: on its next day, never before tomorrow
    /// of the day it was for, and never a day already past. Two parents approving at once make the same copy,
    /// dated at the start of its day, so a parent who missed the latest changes cannot undo an approval made on it.
    /// The first day a new repeating mission can be done: today if it is one of its days, or the next one that is.
    public static func firstDay(of days: Set<Weekday>, from now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        return (0..<7).lazy.compactMap { calendar.date(byAdding: .day, value: $0, to: today) }.first { days.contains(Weekday($0, calendar: calendar)) }
    }

    public static func next(after mission: Mission, now: Date, calendar: Calendar) -> Mission? {
        guard let days = mission.repeats, !days.isEmpty else { return nil }
        let own = calendar.startOfDay(for: mission.availableFrom ?? mission.createdAt)
        guard let following = calendar.date(byAdding: .day, value: 1, to: own) else { return nil }
        let first = max(following, calendar.startOfDay(for: now))
        for offset in 0..<7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: first), days.contains(Weekday(day, calendar: calendar)) else { continue }
            let series = mission.seriesID ?? mission.id
            return Mission(id: "\(series)~\(DayKey(day, calendar: calendar))", childID: mission.childID, title: mission.title, symbol: mission.symbol,
                           minutes: mission.minutes, createdAt: day, repeats: days, availableFrom: day, seriesID: series)
        }
        return nil
    }

    public static func balance(missions: [Mission], redemptions: [Redemption]) -> Int {
        let earned = missions.filter { $0.verdict == .approved }.reduce(0) { $0 + $1.minutes }
        return earned - honoured(redemptions, missions: missions).reduce(0) { $0 + $1.minutes }
    }
}

public enum RequestState: Equatable, Sendable {
    case pending, approved(minutes: Int), declined(message: String), expired
    /// A parent replied to a conversation about a rule.
    case reviewed(message: String)

    /// A request nobody answered stops waiting after half a day.
    public static let lifetime: TimeInterval = 12 * 3600
    /// A conversation about a rule can wait for the weekend.
    public static let reviewLifetime: TimeInterval = 7 * 86_400

    public static func of(_ request: TimeRequest, answer: Answer?, now: Date) -> RequestState {
        let isReview = request.asksReview == true
        if let answer {
            if isReview { return .reviewed(message: answer.message) }
            return answer.approvedMinutes.map { .approved(minutes: $0) } ?? .declined(message: answer.message)
        }
        return now.timeIntervalSince(request.createdAt) > (isReview ? reviewLifetime : lifetime) ? .expired : .pending
    }
}
