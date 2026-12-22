import KidGuardCore
import SwiftUI

struct ActivityView: View {
    @Environment(AppModel.self) private var model
    @State private var childID: String?

    private var filter: some View {
        Picker(t("activity.filter"), selection: $childID) {
            Text(t("activity.everyone")).tag(String?.none)
            ForEach(model.children) { Text($0.name).tag(Optional($0.id)) }
        }
    }

    var body: some View {
        let events = model.family.events(of: childID)
        let days = Dictionary(grouping: events) { model.calendar.startOfDay(for: $0.date) }.sorted { $0.key > $1.key }
        Screen(width: 760) {
            if model.children.count > 1 {
                // Past three names a segmented control cuts them short on a phone.
                if model.children.count > 3 { filter.pickerStyle(.menu).labelsHidden() } else { filter.pickerStyle(.segmented).labelsHidden() }
            }
            if events.isEmpty { EmptyState(mood: .asleep, title: t("activity.empty.title"), message: t("activity.empty.text")).card() }
            ForEach(days, id: \.key) { day, items in
                SectionTitle(Format.day(day, now: model.now))
                VStack(alignment: .leading, spacing: Theme.Space.m) {
                    ForEach(items) { event in
                        let look = EventText.look(event.topic)
                        Row(spacing: Theme.Space.m) {
                            SymbolTile(symbol: look.symbol, color: look.color)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(EventText.describe(event)).font(.subheadline.weight(.medium))
                                Text(model.family.children[event.childID]?.name ?? "").font(.footnote).foregroundStyle(Theme.secondary)
                            }
                            Spacer(minLength: 0)
                            Text(Format.time(event.date)).font(.footnote).foregroundStyle(Theme.secondary).monospacedDigit()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .card()
            }
        }
    }
}

struct WeeklyReportView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        Screen(width: 860) {
            ChildPicker(children: model.children, selection: router.selection(in: model))
            if let child = router.child(in: model) {
                let report = WeeklyReport(usage: model.family.usage(of: child.id), now: model.now, calendar: model.calendar)
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    Row(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Strings.duration(report.average)).font(.display(.largeTitle, .heavy)).contentTransition(.numericText())
                            Text(t("report.average")).foregroundStyle(Theme.secondary)
                        }
                        Spacer()
                        if let trend = report.trend { trendBadge(trend) }
                    }
                    WeekChart(report: report, limits: child.rules.dailyLimits).frame(height: 230)
                    Text(trendText(report)).font(.callout).foregroundStyle(Theme.secondary)
                    Text(todayText(child)).font(.callout)
                }
                .card()
                groups(child, report)
                devices(child, report)
                highlights(child)
            } else {
                EmptyState(mood: .asleep, title: t("home.empty.title"), message: t("home.empty.text")).card()
            }
        }
    }

    private func trendBadge(_ trend: Double) -> some View {
        let isFlat = abs(trend) < 0.02
        return Badge(text: Format.percent(trend, signed: true), symbol: isFlat ? "equal" : trend > 0 ? "arrow.up.right" : "arrow.down.right",
                     color: isFlat ? Theme.secondary : trend > 0 ? Theme.brand : Theme.good)
    }

    /// The day in a sentence, for whoever has no time for charts.
    private func todayText(_ child: ChildProfile) -> String {
        let day = DaySummary(status: model.status(of: child))
        let used = Strings.duration(day.used)
        let first = switch day.margin {
        case nil: t("summary.used", child.name, used)
        case 0: t("summary.even", child.name, used)
        case .some(let margin): t(margin > 0 ? "summary.under" : "summary.over", child.name, used, Strings.duration(abs(margin)))
        }
        return day.topGroup.map { "\(first) \(t("summary.top", $0.name))" } ?? first
    }

    private func trendText(_ report: WeeklyReport) -> String {
        guard let trend = report.trend else { return t("report.noTrend") }
        if abs(trend) < 0.02 { return t("report.same") }
        return t(trend > 0 ? "report.more" : "report.less", Strings.duration(abs(report.total - report.previousTotal)))
    }

    @ViewBuilder private func groups(_ child: ChildProfile, _ report: WeeklyReport) -> some View {
        let items = child.rules.groups.map { ($0, report.byGroup[$0.id] ?? 0) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionTitle(t("report.groups"))
                ForEach(items, id: \.0.id) { group, minutes in
                    Row(spacing: Theme.Space.m) {
                        SymbolTile(symbol: group.symbol, color: group.tint.color)
                        VStack(alignment: .leading, spacing: 6) {
                            Row { Text(group.name).font(.subheadline.weight(.semibold)); Spacer(); Text(Strings.duration(minutes)).font(.subheadline).foregroundStyle(Theme.secondary).monospacedDigit() }
                            ProgressView(value: Double(minutes), total: Double(max(1, items[0].1))).tint(group.tint.color)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }

    @ViewBuilder private func devices(_ child: ChildProfile, _ report: WeeklyReport) -> some View {
        let items = model.family.devices(of: child.id).map { ($0, report.byDevice[$0.id] ?? 0) }.sorted { $0.1 > $1.1 }
        if items.count > 1 {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionTitle(t("report.devices"))
                ForEach(items, id: \.0.id) { device, minutes in
                    Row(spacing: Theme.Space.m) {
                        SymbolTile(symbol: device.symbol, color: child.tint.color)
                        VStack(alignment: .leading, spacing: 6) {
                            Row { Text(device.name).font(.subheadline.weight(.semibold)); Spacer(); Text(Strings.duration(minutes)).font(.subheadline).foregroundStyle(Theme.secondary).monospacedDigit() }
                            ProgressView(value: Double(minutes), total: Double(max(1, items[0].1))).tint(child.tint.color)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }

    private func highlights(_ child: ChildProfile) -> some View {
        let start = model.now.addingTimeInterval(-7 * 86_400)
        let missions = model.family.missions(of: child.id).filter { $0.verdict == .approved && ($0.decidedAt ?? .distantPast) > start }
        let limits = model.family.events(of: child.id).filter { $0.topic == .limitReached && $0.date > start }.count
        let states = model.family.requests(of: child.id).filter { $0.createdAt > start }.map(model.state)
        let approved = states.filter { if case .approved = $0 { true } else { false } }.count
        let declined = states.filter { if case .declined = $0 { true } else { false } }.count
        let arrivals = model.family.events(of: child.id).filter { $0.topic == .arrived && $0.date > start }.count
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Theme.Space.l)], spacing: Theme.Space.l) {
            fact("\(missions.count)", t("report.missions"), "star.fill", Tint.amber.color)
            fact(Strings.duration(missions.reduce(0) { $0 + $1.minutes }), t("report.earned"), "gift.fill", Theme.good)
            fact("\(limits)", t("report.limits"), "hourglass", Theme.brand)
            fact("\(approved)", t("report.approved"), "checkmark.circle.fill", Theme.good)
            fact("\(declined)", t("report.declined"), "xmark.circle.fill", Theme.danger)
            fact("\(arrivals)", t("report.arrivals"), "mappin.circle.fill", Theme.trust)
        }
    }

    private func fact(_ value: String, _ label: String, _ symbol: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            SymbolTile(symbol: symbol, color: color)
            Text(value).font(.display(.title2, .heavy))
            Text(label).font(.footnote).foregroundStyle(Theme.secondary)
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}
