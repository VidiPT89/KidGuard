import KidGuardCore

/// Shared with the monitor extension, which warns with the app closed.
enum WarningText {
    static func describe(_ warning: TimeWarning, _ strings: Strings) -> String {
        switch warning {
        case .day(let minutes): minutes == 1 ? strings("warning.day.one") : strings("warning.day", minutes)
        case .group(let name, let minutes): strings("warning.group", name, minutes)
        case .schedule(let window, let minutes): strings("warning.schedule", name(of: window.schedule, strings), minutes)
        }
    }

    static func name(of schedule: Schedule, _ strings: Strings) -> String {
        switch schedule.kind {
        case .bedtime: strings("schedule.bedtime")
        case .school: strings("schedule.school")
        case .study: strings("schedule.study")
        case .custom: schedule.name.isEmpty ? strings("schedule.custom") : schedule.name
        }
    }
}
