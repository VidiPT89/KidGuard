import KidGuardCore
import SwiftUI

struct MissionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var isAdding = false

    var body: some View {
        Screen {
            ChildPicker(children: model.children, selection: router.selection(in: model))
            if let child = router.child(in: model) {
                Row(spacing: Theme.Space.m) {
                    SymbolTile(symbol: "star.circle.fill", color: Tint.amber.color, size: 50)
                    VStack(alignment: .leading) {
                        Text(t("mission.balance", model.family.balance(of: child.id))).font(.display(.title3)).contentTransition(.numericText())
                        Text(t("mission.balance.text", child.name)).font(.subheadline).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 0)
                    Button { isAdding = true } label: { Label(t("mission.new"), systemImage: "plus") }.buttonStyle(SoftButton())
                }
                .card()
                let missions = model.family.missions(of: child.id)
                if missions.isEmpty { EmptyState(mood: .happy, title: t("mission.empty.title"), message: t("mission.empty.text")).card() }
                section(t("mission.waiting"), missions.filter { model.family.state(of: $0) == .waiting })
                section(t("mission.open"), missions.filter { [.open, .returned].contains(model.family.state(of: $0)) })
                section(t("mission.approved"), Array(missions.filter { model.family.state(of: $0) == .approved }.reversed().prefix(12)))
            } else {
                EmptyState(mood: .asleep, title: t("home.empty.title"), message: t("home.empty.text")).card()
            }
        }
        .sheet(isPresented: $isAdding) { if let child = router.child(in: model) { MissionEditor(child: child) } }
    }

    @ViewBuilder private func section(_ title: String, _ missions: [Mission]) -> some View {
        if !missions.isEmpty {
            SectionTitle(title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 310), spacing: Theme.Space.l, alignment: .top)], spacing: Theme.Space.l) {
                ForEach(missions) { row($0) }
            }
        }
    }

    private func row(_ mission: Mission) -> some View {
        let state = model.family.state(of: mission)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Row(spacing: Theme.Space.m) {
                SymbolTile(symbol: mission.symbol, color: state == .approved ? Theme.good : Theme.brand)
                VStack(alignment: .leading, spacing: 2) {
                    Text(mission.title).font(.headline)
                    Text(t("mission.worth", mission.minutes)).font(.subheadline).foregroundStyle(Theme.secondary)
                    if let days = mission.repeats, state != .approved {
                        Label(capitalised(Format.days(days)), systemImage: "repeat").font(.subheadline).foregroundStyle(Theme.secondary)
                            .accessibilityLabel(t("mission.repeats.label", Format.days(days)))
                    }
                }
                Spacer(minLength: 0)
                if state == .approved {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(Theme.good).accessibilityLabel(t("mission.approved"))
                } else {
                    ConfirmedDelete(question: t(mission.repeats == nil ? "mission.delete.ask" : "mission.delete.series", mission.title)) { model.delete(mission) } label: { Image(systemName: "trash") }
                        .buttonStyle(RoundIcon()).accessibilityLabel(t("mission.delete", mission.title))
                }
            }
            if let day = mission.availableFrom, !mission.isAvailable(at: model.now) {
                Badge(text: t("mission.from", Format.day(day, now: model.now)), symbol: "calendar", color: Theme.trust)
            } else if state == .waiting {
                Row {
                    Button(t("mission.approve")) { model.decide(mission, approve: true) }.buttonStyle(PrimaryButton()).accessibilityIdentifier("approve-\(mission.id)")
                    Button(t("mission.return")) { model.decide(mission, approve: false) }.buttonStyle(SoftButton())
                }
            } else if state == .returned {
                Badge(text: t("mission.returned"), symbol: "arrow.uturn.left", color: Theme.brand)
            }
        }
        .card()
    }
}

private struct MissionEditor: View {
    let child: ChildProfile
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var symbol = "bed.double.fill"
    @State private var minutes = 15
    @State private var repeats: Set<Weekday> = []

    private static let ideas = [("mission.idea.room", "bed.double.fill", 15), ("mission.idea.read", "book.fill", 20), ("mission.idea.table", "fork.knife", 10),
                                ("mission.idea.dog", "dog.fill", 15), ("mission.idea.homework", "pencil.and.ruler.fill", 20), ("mission.idea.plants", "leaf.fill", 10)]
    private static let presets: [Set<Weekday>] = [[], Set(Weekday.allCases), Weekday.schoolDays, [.saturday, .sunday]]
    private static let symbols = ideas.map(\.1) + ["arrow.3.trianglepath", "washer.fill", "figure.run", "music.note", "heart.fill", "star.fill"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    FlowLayout(spacing: Theme.Space.s) {
                        ForEach(Self.ideas, id: \.0) { idea in
                            Button { title = t(idea.0); symbol = idea.1; minutes = idea.2 } label: { Label(t(idea.0), systemImage: idea.1).labelStyle(.titleAndIcon) }.buttonStyle(SoftButton())
                        }
                    }
                } header: { Text(t("mission.for", child.name)) } footer: { Text(t("mission.ideas")) }
                Section {
                    TextField(t("mission.title"), text: $title)
                    Stepper(t("mission.worth", minutes), value: $minutes, in: 5...120, step: 5)
                }
                Section {
                    Picker(t("mission.repeats"), selection: Binding { Self.presets.contains(repeats) ? repeats : nil } set: { repeats = $0 ?? repeats }) {
                        Text(t("mission.repeats.never")).tag(Set<Weekday>?.some([]))
                        Text(capitalised(t("days.every"))).tag(Set<Weekday>?.some(Set(Weekday.allCases)))
                        Text(capitalised(t("days.week"))).tag(Set<Weekday>?.some(Weekday.schoolDays))
                        Text(capitalised(t("days.weekend"))).tag(Set<Weekday>?.some([.saturday, .sunday]))
                        if !Self.presets.contains(repeats) { Text(capitalised(Format.days(repeats))).tag(Set<Weekday>?.none) }
                    }
                    .accessibilityIdentifier("mission-repeats")
                    FlowLayout(spacing: 6) {
                        ForEach(Weekday.mondayFirst, id: \.self) { day in
                            let isOn = repeats.contains(day)
                            Button { if isOn { repeats.remove(day) } else { repeats.insert(day) } } label: {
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
                } footer: {
                    Text(repeats.isEmpty ? t("mission.repeats.once") : t("mission.repeats.help")).foregroundStyle(Theme.secondary)
                }
                Section(t("apps.icon")) { SymbolPicker(symbols: Self.symbols, selection: $symbol) }
            }
            .formStyle(.grouped)
            .navigationTitle(t("mission.new"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.add")) {
                        model.addMission(childID: child.id, title: title.trimmingCharacters(in: .whitespaces), symbol: symbol, minutes: minutes, repeats: repeats)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .sheetFrame()
    }
}

private func capitalised(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }
