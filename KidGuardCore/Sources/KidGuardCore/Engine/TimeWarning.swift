import Foundation

/// A heads-up before the screen closes, so the end never comes as a surprise.
public enum TimeWarning: Hashable, Sendable {
    case day(minutes: Int)
    case group(name: String, minutes: Int)
    case schedule(ScheduleWindow, minutes: Int)

    public static let dayMarks = [15, 5, 1]
    public static let groupMark = 5
    public static let scheduleMark = 5

    /// The warnings that became due between two looks at the rules. A jump over several marks gives only the last one,
    /// and nothing is said about a screen that is already closed.
    public static func due(from old: RuleStatus, at before: Date, to new: RuleStatus, now: Date) -> [TimeWarning] {
        guard !new.isBlocked else { return [] }
        var due: [TimeWarning] = []
        if let left = new.remaining, left > 0, let was = old.remaining, let mark = dayMarks.last(where: { left <= $0 && was > $0 }) {
            due.append(.day(minutes: mark))
        }
        for item in new.groups {
            guard let left = item.remaining, left > 0, left <= groupMark,
                  let was = old.groups.first(where: { $0.id == item.id })?.remaining, was > groupMark else { continue }
            due.append(.group(name: item.group.name, minutes: groupMark))
        }
        if let next = new.next, next.start > now {
            let lead = Double(scheduleMark * 60)
            if next.start.timeIntervalSince(now) <= lead, next.start.timeIntervalSince(before) > lead {
                due.append(.schedule(next, minutes: scheduleMark))
            }
        }
        return due
    }
}
