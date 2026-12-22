import KidGuardCore
import SwiftUI
import WidgetKit

@main
struct KidGuardWidgets: WidgetBundle {
    var body: some Widget {
        TimeLeftWidget()
        #if os(iOS)
        LockScreenWidget()
        #endif
    }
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

#if os(iOS)
/// For the Lock Screen: the time left on a child's iPhone, the requests waiting on a parent's.
struct LockScreenWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockScreen", provider: Provider()) { entry in
            LockScreenView(entry: entry).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName(SharedContainer.strings("widget.lock.name"))
        .description(SharedContainer.strings("widget.lock.text"))
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        let strings = SharedContainer.strings
        if let snapshot = entry.snapshot, Calendar.current.isDate(snapshot.updatedAt, inSameDayAs: entry.date) {
            if let pending = snapshot.pending {
                // A count from hours ago could hide a new request, so it only shows while it is recent.
                let isRecent = entry.date.timeIntervalSince(snapshot.updatedAt) < 2 * 3600
                parent(pending: isRecent ? pending : nil, children: snapshot.children, updated: snapshot.updatedAt, strings: strings)
            } else if let child = snapshot.children.first {
                single(child, strings: strings)
            } else {
                empty
            }
        } else {
            empty
        }
    }

    private func left(_ child: WidgetSnapshot.Child, _ strings: Strings) -> String {
        child.isBlocked ? strings("widget.blocked") : child.remaining.map(Strings.duration) ?? strings("time.noLimit")
    }

    /// Hours and minutes in as little room as a small circle has.
    private func short(_ minutes: Int) -> String {
        minutes >= 60 ? "\(minutes / 60)h\(minutes % 60 == 0 ? "" : String(format: "%02d", minutes % 60))" : "\(minutes)m"
    }

    @ViewBuilder private func single(_ child: WidgetSnapshot.Child, strings: Strings) -> some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: child.isBlocked ? 1 : child.remaining == nil ? 0 : child.progress) {
                Image(systemName: "hourglass")
            } currentValueLabel: {
                if child.isBlocked { Image(systemName: "moon.fill") } else if let remaining = child.remaining { Text(verbatim: short(remaining)) } else { Image(systemName: "infinity") }
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .accessibilityLabel(strings("widget.name"))
            .accessibilityValue(left(child, strings))
        case .accessoryInline:
            Label(child.isBlocked ? strings("widget.blocked") : child.remaining.map { strings("widget.left", Strings.duration($0)) } ?? strings("time.noLimit"), systemImage: "hourglass")
        default:
            VStack(alignment: .leading, spacing: 2) {
                Text(strings("widget.name")).font(.headline).widgetAccentable()
                Text(child.isBlocked ? strings("widget.blocked") : child.remaining.map { strings("widget.left", Strings.duration($0)) } ?? strings("time.noLimit"))
                    .font(.body.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                if child.remaining != nil, !child.isBlocked { ProgressView(value: child.progress) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func parent(pending: Int?, children: [WidgetSnapshot.Child], updated: Date, strings: Strings) -> some View {
        let requests = pending.map { $0 == 0 ? strings("widget.noRequests") : strings("widget.requests", $0) } ?? strings("widget.requests.unknown")
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: pending == 0 ? "checkmark" : "hand.raised.fill").font(.caption)
                    if let pending, pending > 0 { Text(verbatim: "\(pending)").font(.title3.weight(.bold)).widgetAccentable() }
                    if pending == nil { Text(verbatim: "–").font(.title3.weight(.bold)) }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(requests)
        case .accessoryInline:
            Label(requests, systemImage: "hand.raised")
        default:
            VStack(alignment: .leading, spacing: 1) {
                Label(requests, systemImage: "hand.raised.fill").font(.headline).widgetAccentable()
                ForEach(children.prefix(1)) { child in
                    HStack {
                        Text(child.name).lineLimit(1).privacySensitive()
                        Spacer(minLength: 4)
                        Text(left(child, strings)).monospacedDigit().lineLimit(1)
                    }
                    .font(.caption)
                }
                Text(strings("widget.updated", updated.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: strings.language.locale))))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private var empty: some View {
        switch family {
        case .accessoryCircular: ZStack { AccessoryWidgetBackground(); Image(systemName: "shield.lefthalf.filled") }.accessibilityLabel(Text(verbatim: "KidGuard"))
        default: Label { Text(verbatim: "KidGuard") } icon: { Image(systemName: "shield.lefthalf.filled") }
        }
    }
}
#endif
