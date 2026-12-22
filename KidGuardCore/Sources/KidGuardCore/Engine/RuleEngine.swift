import Foundation

public struct ScheduleWindow: Hashable, Sendable {
    public var schedule: Schedule
    public var start: Date
    public var end: Date
}

public struct GroupStatus: Hashable, Identifiable, Sendable {
    public var group: AppGroup
    public var used: Int
    /// Minutes left, or nil when the group has no limit of its own.
    public var remaining: Int?
    public var isBlocked: Bool
    public var id: String { group.id }
}

public struct RuleStatus: Hashable, Sendable {
    public enum State: Hashable, Sendable {
        case free
        case paused(until: Date?)
        case schedule(ScheduleWindow)
        case limitReached
    }

    public var state: State
    public var used: Int
    /// The day's allowance with extra minutes included, or nil when the day has no limit.
    public var allowance: Int?
    public var extra: Int
    public var remaining: Int?
    public var groups: [GroupStatus]
    public var next: ScheduleWindow?

    public var isBlocked: Bool { state != .free }
    /// 0 to 1 of the allowance already used.
    public var progress: Double {
        guard let allowance else { return 0 }
        return allowance == 0 ? 1 : min(1, Double(used) / Double(allowance))
    }
}

/// Turns the family's rules into what a device must do right now. Pure, so it gives the same answer
/// in the app, in the extensions and on the parent's screen.
public struct RuleEngine: Sendable {
    public var calendar: Calendar
    public init(calendar: Calendar = .current) { self.calendar = calendar }

    public func status(rules: RuleSet, used: Int, usedByGroup: [String: Int], grants: [Grant],
                       redeemed: Int, now: Date) -> RuleStatus {
        let today = DayKey(now, calendar: calendar)
        let todays = grants.filter { $0.day == today }
        let general = todays.filter { $0.groupID == nil }
        let extra = general.reduce(0) { $0 + $1.minutes } + redeemed
        let limit = rules.dailyLimits[Weekday(now, calendar: calendar)]
        let allowance = limit.map { min(1440, $0 + extra) }
        let remaining = allowance.map { max(0, $0 - used) }

        let groups = rules.groups.map { group -> GroupStatus in
            let count = usedByGroup[group.id] ?? 0
            let own = todays.filter { $0.groupID == group.id }
            // Lifting a block looks at every grant still running, so time given at 23:50 lasts past midnight.
            let running = grants.filter { $0.groupID == group.id && $0.isRunning(at: now) }
            if group.activeBlock(at: now) != nil {
                return GroupStatus(group: group, used: count, remaining: nil, isBlocked: !running.contains { $0.createdAt >= group.blockedSince ?? .distantPast })
            }
            switch group.policy {
            case .allowed, .alwaysAllowed:
                return GroupStatus(group: group, used: count, remaining: nil, isBlocked: false)
            case .limited(let minutes):
                let left = max(0, minutes + own.reduce(0) { $0 + $1.minutes } - count)
                return GroupStatus(group: group, used: count, remaining: left, isBlocked: left == 0)
            case .blocked:
                return GroupStatus(group: group, used: count, remaining: nil, isBlocked: running.isEmpty)
            }
        }

        let state: RuleStatus.State
        if let pause = rules.pause, pause.isActive(at: now) {
            state = .paused(until: pause.until)
        } else if let window = activeWindow(rules.schedules, now: now, holidayUntil: rules.holidayUntil),
                  !grants.contains(where: { $0.groupID == nil && $0.createdAt >= window.start && $0.isRunning(at: now) }) {
            state = .schedule(window)
        } else if remaining == 0 {
            state = .limitReached
        } else {
            state = .free
        }
        return RuleStatus(state: state, used: used, allowance: allowance, extra: extra, remaining: remaining,
                          groups: groups, next: nextWindow(rules.schedules, after: now, holidayUntil: rules.holidayUntil))
    }

    /// The window in force. With overlapping schedules, the one that ends last wins, so nothing opens in between.
    public func activeWindow(_ schedules: [Schedule], now: Date, holidayUntil: Date? = nil) -> ScheduleWindow? {
        windows(schedules, around: now, days: -1...0, holidayUntil: holidayUntil)
            .filter { $0.start <= now && now < $0.end }
            .max { $0.end < $1.end }
    }

    public func nextWindow(_ schedules: [Schedule], after now: Date, holidayUntil: Date? = nil) -> ScheduleWindow? {
        windows(schedules, around: now, days: 0...7, holidayUntil: holidayUntil).filter { $0.start > now }.min { $0.start < $1.start }
    }

    /// What the day looks like: every window that touches it, cut at both midnights.
    public func today(_ rules: RuleSet, now: Date) -> [ScheduleWindow] {
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return [] }
        return windows(rules.schedules, around: now, days: -1...0, holidayUntil: rules.holidayUntil)
            .filter { $0.end > start && $0.start < end }
            .map { ScheduleWindow(schedule: $0.schedule, start: max($0.start, start), end: min($0.end, end)) }
            .sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    private func windows(_ schedules: [Schedule], around now: Date, days: ClosedRange<Int>, holidayUntil: Date?) -> [ScheduleWindow] {
        let today = calendar.startOfDay(for: now)
        return days.flatMap { offset -> [ScheduleWindow] in
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  let following = calendar.date(byAdding: .day, value: 1, to: day) else { return [] }
            let weekday = Weekday(day, calendar: calendar)
            return schedules.compactMap { schedule in
                guard schedule.isEnabled, schedule.days.contains(weekday) else { return nil }
                let start = schedule.start.date(on: day, calendar: calendar)
                let end = schedule.end.date(on: schedule.end <= schedule.start ? following : day, calendar: calendar)
                let isSchoolTime = schedule.kind == .school || schedule.kind == .study
                if isSchoolTime, let holidayUntil, start < holidayUntil { return nil }
                return ScheduleWindow(schedule: schedule, start: start, end: end)
            }
        }
    }
}
