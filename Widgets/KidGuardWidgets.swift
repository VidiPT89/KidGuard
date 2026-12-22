import KidGuardCore
import SwiftUI
import WidgetKit

@main
struct KidGuardWidgets: WidgetBundle {
    var body: some Widget { TimeLeftWidget() }
}

struct TimeLeftWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TimeLeft", provider: Provider()) { entry in
            TimeLeftView(entry: entry).containerBackground(Theme.background, for: .widget)
        }
        .configurationDisplayName(SharedContainer.strings("widget.name"))
        .description(SharedContainer.strings("widget.text"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: nil) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // The app reloads this when something changes; the hourly pass keeps "updated ago" honest, and a second
        // entry at midnight stops yesterday's minutes from showing as today's.
        let now = load()
        var entries = [now]
        if let midnight = Calendar.current.nextDate(after: .now, matching: DateComponents(hour: 0, minute: 0), matchingPolicy: .nextTime),
           midnight < .now.addingTimeInterval(3600) {
            entries.append(Entry(date: midnight, snapshot: now.snapshot))
        }
        completion(Timeline(entries: entries, policy: .after(.now.addingTimeInterval(3600))))
    }

    private func load() -> Entry {
        let snapshot = SharedContainer.isSigned ? SharedContainer.store.load(WidgetSnapshot.self, from: WidgetSnapshot.file) : nil
        return Entry(date: .now, snapshot: snapshot)
    }
}

struct TimeLeftView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let strings = SharedContainer.strings
        if let snapshot = entry.snapshot, !snapshot.children.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                // Yesterday's minutes would be a lie today.
                let isToday = Calendar.current.isDate(snapshot.updatedAt, inSameDayAs: entry.date)
                ForEach(snapshot.children.prefix(family == .systemSmall ? 2 : 3)) { child in
                    HStack(spacing: 8) {
                        Circle().fill(child.tint.color.gradient).frame(width: 24, height: 24)
                            .overlay(Text(child.name.prefix(1)).font(.system(size: 12, weight: .heavy, design: .rounded)).foregroundStyle(Theme.background))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(child.name).font(.caption.weight(.semibold)).lineLimit(1).privacySensitive()
                            Text(!isToday ? "–" : child.isBlocked ? strings("widget.blocked") : child.remaining.map(Strings.duration) ?? strings("time.noLimit"))
                                .font(.system(.headline, design: .rounded, weight: .bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                            if family == .systemMedium, isToday { ProgressView(value: child.progress).tint(child.progress > 0.9 ? Theme.danger : Theme.brand) }
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Spacer(minLength: 0)
                Text(strings("widget.updated", snapshot.updatedAt.formatted(Date.FormatStyle(date: isToday ? .omitted : .abbreviated, time: .shortened, locale: strings.language.locale))))
                    .font(.caption2).foregroundStyle(Theme.secondary)
            }
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(spacing: 6) {
                Mascot(mood: .happy).frame(width: 74, height: 74)
                Text(strings("widget.empty")).font(.caption).multilineTextAlignment(.center).foregroundStyle(Theme.secondary)
            }
        }
    }
}
