import KidGuardCore
import SwiftUI

/// The day from midnight to midnight, with every schedule in its place and a mark for now.
struct DayStrip: View {
    let windows: [ScheduleWindow]
    let now: Date
    let calendar: Calendar

    var body: some View {
        let start = calendar.startOfDay(for: now)
        let length = max(1, (calendar.date(byAdding: .day, value: 1, to: start) ?? now).timeIntervalSince(start))
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.good.opacity(0.22)).frame(height: 18)
                    ForEach(windows, id: \.self) { window in
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(window.schedule.color)
                            .frame(width: max(4, width * window.end.timeIntervalSince(window.start) / length), height: 18)
                            .offset(x: width * window.start.timeIntervalSince(start) / length)
                    }
                    Capsule().fill(Theme.text).frame(width: 4, height: 30).overlay(Capsule().strokeBorder(Theme.surface, lineWidth: 1))
                        .offset(x: min(width - 4, max(0, width * now.timeIntervalSince(start) / length - 2)))
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 30)
            HStack {
                ForEach([0, 6, 12, 18, 24], id: \.self) { hour in
                    Text(verbatim: "\(hour) h").font(.caption2).foregroundStyle(Theme.secondary)
                    if hour < 24 { Spacer(minLength: 0) }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The strip and the same schedules in words, with the one in force marked.
struct DayPlan: View {
    let rules: RuleSet
    var showsList = true
    @Environment(AppModel.self) private var model

    var body: some View {
        let windows = RuleEngine(calendar: model.calendar).today(rules, now: model.now)
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            DayStrip(windows: windows, now: model.now, calendar: model.calendar)
            if showsList {
                ForEach(windows, id: \.self) { window in
                    let isNow = window.start <= model.now && model.now < window.end
                    HStack(spacing: Theme.Space.s) {
                        Image(systemName: window.schedule.symbol).foregroundStyle(window.schedule.color).frame(width: 24)
                        Text(window.schedule.title).fontWeight(isNow ? .bold : .regular)
                        Spacer(minLength: Theme.Space.s)
                        if isNow { Badge(text: t("day.now"), symbol: "clock.fill", color: window.schedule.color) }
                        Text(verbatim: "\(Format.time(window.schedule.start)) – \(Format.time(window.schedule.end))").foregroundStyle(Theme.secondary).monospacedDigit()
                    }
                    .font(.subheadline)
                    .opacity(window.end <= model.now ? 0.6 : 1)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

extension Schedule {
    var color: Color {
        switch kind {
        case .bedtime: Theme.trust
        case .school: Theme.brand
        case .study: Tint.violet.color
        case .custom: Tint.teal.color
        }
    }
}
