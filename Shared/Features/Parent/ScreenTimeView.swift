import Charts
import KidGuardCore
import SwiftUI

struct ScreenTimeView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    #if os(iOS)
    /// Tabs show whenever the window is narrow, an iPad in Split View included, so these follow the width too.
    @Environment(\.horizontalSizeClass) private var width
    #endif
    @State private var editing: Schedule?
    @State private var changing: DayChangeEditor.Target?

    var body: some View {
        Screen {
            ChildPicker(children: model.children, selection: router.selection(in: model))
            if let child = router.child(in: model) {
                let status = model.status(of: child)
                #if os(iOS)
                if width == .compact {
                    Button { router.open(.apps, child: child.id) } label: {
                        HStack { Label(t("time.openApps"), systemImage: Destination.apps.symbol); Spacer(); Image(systemName: "chevron.right") }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SoftButton(isWide: true))
                }
                #endif
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: Theme.Space.l) {
                        today(child, status).frame(width: 330)
                        week(child).frame(minWidth: 380)
                    }
                    VStack(spacing: Theme.Space.l) { today(child, status); week(child) }
                }
                limits(child)
                schedules(child)
                holidays(child)
                RulesFileCard(child: child)
            } else {
                EmptyState(mood: .asleep, title: t("home.empty.title"), message: t("home.empty.text")).card()
            }
        }
        .sheet(item: $editing) { schedule in
            if let child = router.child(in: model) { ScheduleEditor(child: child, schedule: schedule) }
        }
        .sheet(item: $changing) { target in
            if let child = router.child(in: model) { DayChangeEditor(child: child, schedule: target.schedule, day: target.day) }
        }
    }

    private func today(_ child: ChildProfile, _ status: RuleStatus) -> some View {
        let look = StatusLook(status)
        return VStack(spacing: Theme.Space.m) {
            TimeRing(progress: status.progress, isMuted: status.allowance == nil, lineWidth: 16) {
                VStack(spacing: 2) {
                    Text(Strings.duration(status.used)).font(.display(.title, .heavy)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
                        .contentTransition(.numericText())
                    Text(status.allowance.map { t("time.of", Strings.duration($0)) } ?? t("time.noLimitToday"))
                        .font(.subheadline).foregroundStyle(Theme.secondary).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(width: 190, height: 190)
            .accessibilityElement(children: .combine)
            Badge(text: look.title, symbol: look.symbol, color: look.color)
            WaitingNote(child: child)
            Row(spacing: Theme.Space.s) {
                ForEach([15, 30, 60], id: \.self) { minutes in
                    Button { Feedback.play(.success); model.give(minutes, to: child.id) } label: { Text(verbatim: "+\(minutes)") }
                        .buttonStyle(SoftButton(color: Theme.good, isWide: true))
                        .accessibilityLabel(t("time.give", minutes))
                }
            }
            PauseButton(child: child, isPaused: { if case .paused = status.state { true } else { false } }())
            if status.extra > 0 { Text(t("time.extra", status.extra)).font(.footnote).foregroundStyle(Theme.secondary) }
        }
        .frame(maxWidth: .infinity)
        .card()
        .animation(Theme.Motion.smooth, value: status)
    }

    private func week(_ child: ChildProfile) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionTitle(t("time.week"))
            WeekChart(report: WeeklyReport(usage: model.family.usage(of: child.id), now: model.now, calendar: model.calendar), limits: child.rules.dailyLimits)
                .frame(minHeight: 236)
        }
        .card()
    }

    private func limits(_ child: ChildProfile) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Row {
                SectionTitle(t("time.limits"))
                Spacer()
                Settled(value: child.id) {
                    Menu {
                        ForEach([60, 90, 120, 150, 180, 240], id: \.self) { minutes in
                            Button(Strings.duration(minutes)) {
                                model.update(child) { $0.rules.dailyLimits = Dictionary(uniqueKeysWithValues: Weekday.allCases.map { ($0, minutes) }) }
                            }
                        }
                        Button(t("time.noLimit")) { model.update(child) { $0.rules.dailyLimits = [:] } }
                    } label: { Text(t("time.applyAll")).foregroundStyle(Theme.brand).frame(minHeight: Theme.minimumTarget).contentShape(Rectangle()) }
                    .font(.subheadline.weight(.semibold))
                    #if os(macOS)
                    .fixedSize()
                    #endif
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 290), spacing: Theme.Space.xl)], spacing: Theme.Space.xs) {
                ForEach(Weekday.mondayFirst, id: \.self) { day in LimitRow(child: child, day: day) }
            }
        }
        .card()
    }

    /// Good starting points, all of them editable before saving.
    private var templates: [Schedule] {
        [Schedule(id: "bedtime", kind: .bedtime, days: Set(Weekday.allCases), start: TimeOfDay(21, 30), end: TimeOfDay(7, 0)),
         Schedule(id: "school", kind: .school, days: Weekday.schoolDays, start: TimeOfDay(8, 30), end: TimeOfDay(16, 0)),
         Schedule(id: "study", kind: .study, days: Weekday.schoolDays, start: TimeOfDay(17, 30), end: TimeOfDay(18, 30)),
         Schedule(id: "family", kind: .custom, name: t("schedule.familyTime"), days: Set(Weekday.allCases), start: TimeOfDay(19, 30), end: TimeOfDay(20, 30)),
         Schedule(id: "custom", kind: .custom, days: Weekday.schoolDays, start: TimeOfDay(18, 0), end: TimeOfDay(19, 0))]
    }

    /// Adds what is missing. Schedules that are already there stay as they are.
    private func copySchedules(from other: ChildProfile, to child: ChildProfile) {
        Feedback.play(.success)
        withAnimation(Theme.Motion.smooth) {
            model.update(child) { item in
                for schedule in other.rules.schedules where !item.rules.schedules.contains(where: { $0.with(id: schedule.id) == schedule }) {
                    guard item.rules.schedules.count < RulesFile.maximumSchedules else { break }
                    item.rules.schedules.append(schedule.with(id: UUID().uuidString))
                }
            }
        }
    }

    private func holidays(_ child: ChildProfile) -> some View {
        let calendar = model.calendar
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: model.now)) ?? model.now
        let isOn = child.rules.isOnHoliday(at: model.now)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Toggle(isOn: Binding { isOn } set: { value in
                withAnimation(Theme.Motion.smooth) {
                    model.update(child) { $0.rules.holidayUntil = value ? calendar.date(byAdding: .day, value: 7, to: tomorrow) : nil }
                }
            }) {
                Row(spacing: Theme.Space.m) {
                    SymbolTile(symbol: "beach.umbrella.fill", color: Tint.amber.color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t("holiday.title")).font(.headline)
                        Text(t("holiday.text")).font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                }
            }
            .toggleStyle(.switch)
            .accessibilityIdentifier("holiday")
            if isOn, let until = child.rules.holidayUntil {
                DatePicker(t("holiday.back"), selection: Binding { until } set: { date in
                    model.update(child) { $0.rules.holidayUntil = max(tomorrow, calendar.startOfDay(for: date)) }
                }, in: tomorrow..., displayedComponents: .date)
                .environment(\.locale, Format.locale)
                .accessibilityIdentifier("holiday-until")
            }
        }
        .card()
    }

    private func schedules(_ child: ChildProfile) -> some View {
        let others = model.children.filter { $0.id != child.id && !$0.rules.schedules.isEmpty }
        let isFull = child.rules.schedules.count >= RulesFile.maximumSchedules
        let engine = RuleEngine(calendar: model.calendar)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Row {
                SectionTitle(t("time.schedules"))
                Spacer()
                Settled(value: [child] + others) {
                    Menu {
                        ForEach(templates) { template in Button { editing = template.with(id: UUID().uuidString) } label: { Label(template.title, systemImage: template.symbol) } }
                        ForEach(others) { other in
                            Button { copySchedules(from: other, to: child) } label: { Label(t("time.copyFrom", other.name), systemImage: "doc.on.doc") }
                        }
                    } label: { Label(t("common.add"), systemImage: "plus") }
                    #if os(macOS)
                    .menuStyle(.button)
                    .fixedSize()
                    #endif
                    .menuIndicator(.hidden)
                    .buttonStyle(SoftButton())
                    .disabled(isFull)
                    .accessibilityIdentifier("add-schedule")
                }
            }
            if child.rules.schedules.contains(where: \.isEnabled) { DayPlan(rules: child.rules, showsList: false) }
            if child.rules.schedules.isEmpty { Text(t("time.schedules.empty")).foregroundStyle(Theme.secondary) }
            // The system follows a limited number of schedules on the child's device; past that, one would be left out without a word.
            if isFull { Text(t("time.schedules.full", RulesFile.maximumSchedules)).font(.footnote).foregroundStyle(Theme.secondary) }
            ForEach(child.rules.schedules) { schedule in
                Row(spacing: Theme.Space.m) {
                    Button { editing = schedule } label: {
                        Row(spacing: Theme.Space.m) {
                            SymbolTile(symbol: schedule.symbol, color: Theme.trust)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(schedule.title).font(.headline)
                                Text("\(Format.time(schedule.start)) – \(Format.time(schedule.end)) · \(Format.days(schedule.days))")
                                    .font(.subheadline).foregroundStyle(Theme.secondary).multilineTextAlignment(.leading)
                                if let day = engine.changeableDay(of: schedule, in: child.rules, now: model.now), let change = child.rules.change(of: schedule.id, on: day) {
                                    Label(DayChangeEditor.describe(change), systemImage: "calendar.badge.clock")
                                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.brand)
                                        .accessibilityIdentifier("today-label-\(schedule.id)")
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(t("common.edit"))
                    // The day is fixed when the sheet opens, so a clock passing 07:00 meanwhile cannot move the edit to another night.
                    if let day = engine.changeableDay(of: schedule, in: child.rules, now: model.now) {
                        Button { changing = .init(schedule: schedule, day: day) } label: { Image(systemName: "calendar.badge.clock") }
                            .buttonStyle(RoundIcon())
                            .accessibilityLabel(t("today.change.for", schedule.title))
                            .accessibilityIdentifier("today-\(schedule.id)")
                    }
                    Toggle(schedule.title, isOn: Binding { schedule.isEnabled } set: { value in
                        model.update(child) { item in
                            if let index = item.rules.schedules.firstIndex(where: { $0.id == schedule.id }) { item.rules.schedules[index].isEnabled = value }
                        }
                    })
                    .labelsHidden()
                    .toggleStyle(.switch)
                }
            }
        }
        .card()
    }
}

private struct LimitRow: View {
    let child: ChildProfile
    let day: Weekday
    @Environment(AppModel.self) private var model

    var body: some View {
        let limit = child.rules.dailyLimits[day]
        Row {
            Text(Format.weekday(day)).frame(minWidth: 96, alignment: .leading)
            Spacer(minLength: 0)
            Button { set((limit ?? 135) - 15) } label: { Image(systemName: "minus.circle.fill") }
                .disabled(limit == 0).accessibilityLabel(t("time.less", Format.weekday(day)))
            Text(limit.map(Strings.duration) ?? t("time.noLimit"))
                .font(.display(.body, .semibold)).monospacedDigit().contentTransition(.numericText())
                .frame(minWidth: 92)
            Button { set((limit ?? 105) + 15) } label: { Image(systemName: "plus.circle.fill") }
                .disabled((limit ?? 0) >= 720).accessibilityLabel(t("time.more", Format.weekday(day)))
        }
        .buttonStyle(RoundIcon())
        .frame(minHeight: Theme.minimumTarget)
    }

    private func set(_ minutes: Int) {
        Feedback.haptic(.tap)
        withAnimation(Theme.Motion.quick) { model.update(child) { $0.rules.dailyLimits[day] = max(0, minutes) } }
    }
}

struct RoundIcon: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.title2).foregroundStyle(Theme.brand).opacity(isEnabled ? configuration.isPressed ? 0.6 : 1 : 0.3)
            .frame(width: Theme.minimumTarget, height: Theme.minimumTarget).contentShape(Rectangle())
    }
}

struct WeekChart: View {
    let report: WeeklyReport
    var limits: [Weekday: Int] = [:]

    var body: some View {
        let calendar = Calendar.current
        Chart(report.days) { day in
            let weekday = Weekday(day.date, calendar: calendar)
            let isOver = limits[weekday].map { day.minutes > $0 } ?? false
            BarMark(x: .value("day", Format.weekday(weekday, short: true)), y: .value("minutes", day.minutes), width: .ratio(0.55))
                .foregroundStyle((isOver ? Theme.brand : Theme.trust).gradient)
                .cornerRadius(6)
                .accessibilityLabel(Format.weekday(weekday))
                .accessibilityValue(Strings.duration(day.minutes))
            if let limit = limits[weekday] {
                RectangleMark(x: .value("day", Format.weekday(weekday, short: true)), y: .value("limit", limit), width: .ratio(0.8), height: 2)
                    .foregroundStyle(Theme.secondary)
                    .accessibilityHidden(true)
            }
        }
        .chartYAxis {
            AxisMarks(values: .stride(by: 60)) { value in
                AxisGridLine().foregroundStyle(Theme.text.opacity(0.08))
                AxisValueLabel { if let minutes = value.as(Int.self) { Text(verbatim: "\(minutes / 60) h").foregroundStyle(Theme.secondary) } }
            }
        }
        .chartXAxis { AxisMarks { AxisValueLabel().foregroundStyle(Theme.secondary) } }
        // Seven days have to fit side by side.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

struct ScheduleEditor: View {
    let child: ChildProfile
    @State var schedule: Schedule
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let exists = child.rules.schedules.contains { $0.id == schedule.id }
        NavigationStack {
            Form {
                Section {
                    Picker(t("schedule.kind"), selection: $schedule.kind) {
                        ForEach(Schedule.Kind.allCases, id: \.self) { Text(t("schedule.\($0.rawValue)")).tag($0) }
                    }
                    if schedule.kind == .custom { TextField(t("schedule.name"), text: $schedule.name) }
                }
                Section {
                    DatePicker(t("schedule.start"), selection: time(\.start), displayedComponents: .hourAndMinute)
                    DatePicker(t("schedule.end"), selection: time(\.end), displayedComponents: .hourAndMinute)
                } footer: {
                    Text(isTooShort ? t("schedule.short") : schedule.end <= schedule.start ? t("schedule.overnight") : t("schedule.help"))
                        .foregroundStyle(isTooShort ? Theme.danger : Theme.secondary)
                }
                if let other = overlapping {
                    Section { Label(t("schedule.overlap", other.title), systemImage: "info.circle").foregroundStyle(Theme.secondary) }
                }
                Section(t("schedule.days")) {
                    FlowLayout(spacing: 6) {
                        ForEach(Weekday.mondayFirst, id: \.self) { day in
                            let isOn = schedule.days.contains(day)
                            Button { if isOn { schedule.days.remove(day) } else { schedule.days.insert(day) } } label: {
                                Text(Format.weekday(day, short: true)).font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isOn ? Theme.onFill : Theme.text)
                                    .frame(minWidth: Theme.minimumTarget, minHeight: Theme.minimumTarget)
                                    .background(isOn ? Theme.brandFill : Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Format.weekday(day))
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                        }
                    }
                }
                if exists {
                    Section {
                        ConfirmedDelete(t("common.delete"), question: t("schedule.delete.ask", schedule.title)) {
                            model.update(child) { $0.rules.schedules.removeAll { $0.id == schedule.id } }
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(exists ? t("schedule.edit") : t("schedule.new"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.save")) {
                        model.update(child) { item in
                            if let index = item.rules.schedules.firstIndex(where: { $0.id == schedule.id }) { item.rules.schedules[index] = schedule } else { item.rules.schedules.append(schedule) }
                        }
                        dismiss()
                    }
                    .disabled(schedule.days.isEmpty || isTooShort)
                }
            }
        }
        .environment(\.locale, model.preferences.language.locale)
        .sheetFrame()
    }

    /// Overlapping is allowed, but worth knowing before saving.
    private var overlapping: Schedule? { child.rules.schedules.first { $0.id != schedule.id && $0.isEnabled && $0.overlaps(schedule) } }

    /// Screen Time does not follow anything shorter than fifteen minutes.
    private var isTooShort: Bool {
        let length = (schedule.end.minutes - schedule.start.minutes + 1440) % 1440
        return length > 0 && length < 15
    }

    private func time(_ path: WritableKeyPath<Schedule, TimeOfDay>) -> Binding<Date> {
        Binding { schedule[keyPath: path].date(on: Date(), calendar: .current) } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            schedule[keyPath: path] = TimeOfDay(parts.hour ?? 0, parts.minute ?? 0)
        }
    }
}

/// Changes one schedule for a single day. The next day it is back as usual by itself.
struct DayChangeEditor: View {
    enum Choice: Hashable { case usual, times, rest }
    struct Target: Identifiable {
        let schedule: Schedule
        let day: DayKey
        var id: String { "\(schedule.id)|\(day)" }
    }

    let child: ChildProfile
    let schedule: Schedule
    let day: DayKey
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var choice = Choice.usual
    @State private var start = TimeOfDay(0)
    @State private var end = TimeOfDay(0)

    static func describe(_ change: ScheduleChange) -> String {
        guard let start = change.start, let end = change.end else { return t("today.label.rest") }
        return t("today.label.times", "\(Format.time(start)) – \(Format.time(end))")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(t("today.change"), selection: $choice) {
                        Text(t("today.usual")).tag(Choice.usual)
                        Text(t("today.times")).tag(Choice.times)
                        Text(t("today.rest")).tag(Choice.rest)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("today-choice")
                } header: {
                    Text(verbatim: "\(schedule.title) · \(Format.time(schedule.start)) – \(Format.time(schedule.end))")
                } footer: {
                    Text(t("today.change.help")).foregroundStyle(Theme.secondary)
                }
                if choice == .times {
                    Section {
                        DatePicker(t("schedule.start"), selection: time($start), displayedComponents: .hourAndMinute)
                        DatePicker(t("schedule.end"), selection: time($end), displayedComponents: .hourAndMinute)
                    } footer: {
                        Text(isTooShort ? t("schedule.short") : end <= start ? t("schedule.overnight") : "")
                            .foregroundStyle(isTooShort ? Theme.danger : Theme.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(t("today.change"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.save")) { save(); dismiss() }
                        .disabled(choice == .times && isTooShort)
                        .accessibilityIdentifier("today-save")
                }
            }
        }
        .environment(\.locale, model.preferences.language.locale)
        .sheetFrame()
        .onAppear {
            let change = child.rules.change(of: schedule.id, on: day)
            start = change?.start ?? schedule.start
            end = change?.end ?? schedule.end
            choice = change.map { $0.skips ? .rest : .times } ?? .usual
        }
    }

    /// Screen Time does not follow anything shorter than fifteen minutes, and the same start and end would mean a whole day.
    private var isTooShort: Bool {
        let length = (end.minutes - start.minutes + 1440) % 1440
        return length < 15
    }

    private func save() {
        Feedback.play(.success)
        let change: ScheduleChange? = switch choice {
        case .usual: nil
        case .rest: ScheduleChange(scheduleID: schedule.id, day: day)
        case .times: start == schedule.start && end == schedule.end ? nil : ScheduleChange(scheduleID: schedule.id, day: day, start: start, end: end)
        }
        let yesterday = model.calendar.date(byAdding: .day, value: -1, to: model.now) ?? model.now
        model.update(child) { $0.rules.setChange(change, of: schedule.id, on: day, keepingFrom: DayKey(yesterday, calendar: model.calendar)) }
    }

    private func time(_ value: Binding<TimeOfDay>) -> Binding<Date> {
        Binding { value.wrappedValue.date(on: Date(), calendar: .current) } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            value.wrappedValue = TimeOfDay(parts.hour ?? 0, parts.minute ?? 0)
        }
    }
}
