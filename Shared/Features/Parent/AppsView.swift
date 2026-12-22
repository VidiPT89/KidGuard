import KidGuardCore
import SwiftUI

struct AppsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var editing: AppGroup?
    @State private var site = ""
    @State private var siteError = false

    var body: some View {
        Screen {
            ChildPicker(children: model.children, selection: router.selection(in: model))
            if let child = router.child(in: model) {
                let status = model.status(of: child)
                Row {
                    SectionTitle(t("apps.groups"))
                    Spacer()
                    Button { editing = AppGroup(name: "", symbol: Self.symbols[0], tint: .violet) } label: { Label(t("apps.new"), systemImage: "plus") }
                        .buttonStyle(SoftButton())
                }
                if child.rules.groups.isEmpty { EmptyState(mood: .asleep, title: t("apps.empty.title"), message: t("apps.empty.text")).card() }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 310), spacing: Theme.Space.l, alignment: .top)], spacing: Theme.Space.l) {
                    ForEach(status.groups) { item in GroupCard(child: child, status: item) { editing = item.group } }
                }
                Label(t("apps.privacy"), systemImage: "hand.raised.fill").font(.footnote).foregroundStyle(Theme.secondary)
                webFilter(child)
            } else {
                EmptyState(mood: .asleep, title: t("home.empty.title"), message: t("home.empty.text")).card()
            }
        }
        .sheet(item: $editing) { group in
            if let child = router.child(in: model) { GroupEditor(child: child, group: group) }
        }
        // An address typed for one child must not be added to the next one picked.
        .onChange(of: router.childID) {
            site = ""
            siteError = false
        }
    }

    static let symbols = ["gamecontroller.fill", "bubble.left.and.bubble.right.fill", "play.rectangle.fill", "music.note", "book.fill", "paintpalette.fill",
                          "camera.fill", "cart.fill", "globe", "sportscourt.fill", "graduationcap.fill", "app.fill"]

    private func webFilter(_ child: ChildProfile) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionTitle(t("web.title"))
            Text(t("web.text")).font(.subheadline).foregroundStyle(Theme.secondary)
            Toggle(t("web.adult"), isOn: Binding { child.rules.web.limitsAdultContent } set: { value in model.update(child) { $0.rules.web.limitsAdultContent = value } })
                .toggleStyle(.switch)
            // The field gets the whole width; beside two buttons it was too narrow to read an address on a phone.
            TextField(t("web.placeholder"), text: $site)
                .textFieldStyle(.roundedBorder).autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.never).keyboardType(.URL)
                #endif
            Row {
                Button(t("web.block")) { add(to: \.blocked, child) }.buttonStyle(SoftButton(color: Theme.danger))
                Button(t("web.allow")) { add(to: \.allowed, child) }.buttonStyle(SoftButton(color: Theme.good))
            }
            if siteError { Text(t("web.invalid")).font(.footnote).foregroundStyle(Theme.danger) }
            sites(t("web.blocked"), child, \.blocked, Theme.danger)
            sites(t("web.allowed"), child, \.allowed, Theme.good)
        }
        .card()
    }

    @ViewBuilder private func sites(_ title: String, _ child: ChildProfile, _ list: WritableKeyPath<WebFilter, [String]>, _ color: Color) -> some View {
        let items = child.rules.web[keyPath: list]
        if !items.isEmpty {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(color)
            FlowLayout(spacing: Theme.Space.s) {
                ForEach(items, id: \.self) { item in
                    Button { model.update(child) { $0.rules.web[keyPath: list].removeAll { $0 == item } } } label: { Label(item, systemImage: "xmark") }
                        .buttonStyle(SoftButton(color: Theme.text))
                        .accessibilityLabel(t("web.remove", item))
                }
            }
        }
    }

    private func add(to list: WritableKeyPath<WebFilter, [String]>, _ child: ChildProfile) {
        guard let domain = WebFilter.domain(from: site) else { siteError = true; return }
        siteError = false
        site = ""
        model.update(child) {
            $0.rules.web.blocked.removeAll { $0 == domain }
            $0.rules.web.allowed.removeAll { $0 == domain }
            $0.rules.web[keyPath: list].append(domain)
        }
    }
}

private struct GroupCard: View {
    let child: ChildProfile
    let status: GroupStatus
    let edit: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        let group = status.group
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Row(spacing: Theme.Space.m) {
                SymbolTile(symbol: group.symbol, color: group.tint.color, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name).font(.display(.headline))
                    Text(t("apps.usedToday", Strings.duration(status.used))).font(.subheadline).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
                Button(action: edit) { Image(systemName: "pencil") }.buttonStyle(RoundIcon()).accessibilityLabel(t("apps.edit", group.name))
            }
            Settled(value: group) {
                Picker(t("apps.policy"), selection: Binding { PolicyChoice(group.policy) } set: { set($0.policy(keeping: group.policy)) }) {
                    ForEach(PolicyChoice.allCases, id: \.self) { Text(t("policy.\($0.rawValue)")).tag($0) }
                }
                .labelsHidden()
                #if os(iOS)
                .pickerStyle(.menu)
                #endif
            }
            if group.policy != .alwaysAllowed, group.policy != .blocked { blockForNow(group) }
            if case .limited(let minutes) = group.policy {
                HStack {
                    ProgressView(value: min(1, Double(status.used) / Double(max(1, minutes)))).tint(status.isBlocked ? Theme.danger : group.tint.color)
                        // The minutes used are already said above.
                        .accessibilityHidden(true)
                    Button { set(.limited(minutes: max(0, minutes - 15))) } label: { Image(systemName: "minus.circle.fill") }
                        .disabled(minutes == 0).accessibilityLabel(t("time.less", group.name))
                    Text(Strings.duration(minutes)).font(.display(.body, .semibold)).monospacedDigit().contentTransition(.numericText()).fixedSize()
                    Button { set(.limited(minutes: min(720, minutes + 15))) } label: { Image(systemName: "plus.circle.fill") }
                        .accessibilityLabel(t("time.more", group.name))
                }
                .buttonStyle(RoundIcon())
            }
        }
        .card()
    }

    @ViewBuilder private func blockForNow(_ group: AppGroup) -> some View {
        let calendar = model.calendar
        if let until = group.activeBlock(at: model.now) {
            Settled(value: until) {
                Row {
                    Image(systemName: "lock.fill").foregroundStyle(Theme.danger).accessibilityHidden(true)
                    DatePicker(t("block.now.until"), selection: Binding { until } set: { date in
                        // A time that has already passed means tomorrow.
                        let time = calendar.dateComponents([.hour, .minute], from: date)
                        if let next = calendar.nextDate(after: model.now, matching: time, matchingPolicy: .nextTime) { model.block(group, of: child, until: next) }
                    }, displayedComponents: .hourAndMinute)
                    .environment(\.locale, Format.locale)
                    Button(t("block.now.lift")) { withAnimation(Theme.Motion.quick) { model.block(group, of: child, until: nil) } }
                        .buttonStyle(SoftButton(color: Theme.good)).accessibilityIdentifier("unblock-\(group.id)")
                }
            }
        } else {
            Settled(value: group) {
                Menu {
                    ForEach([1, 2, 4], id: \.self) { hours in
                        Button(t(hours == 1 ? "block.now.hour" : "block.now.hours", hours)) { block(group, until: model.now.addingTimeInterval(Double(hours) * 3600)) }
                    }
                    Button(t("block.now.today")) { block(group, until: calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: model.now))) }
                } label: { Label(t("block.now"), systemImage: "lock.fill") }
                #if os(macOS)
                .menuStyle(.button)
                #endif
                .menuIndicator(.hidden)
                .buttonStyle(SoftButton(color: Theme.danger, isWide: true))
                .accessibilityIdentifier("block-\(group.id)")
            }
        }
    }

    private func block(_ group: AppGroup, until date: Date?) {
        withAnimation(Theme.Motion.quick) { model.block(group, of: child, until: date) }
    }

    private func set(_ policy: GroupPolicy) {
        Feedback.haptic(.tap)
        withAnimation(Theme.Motion.quick) {
            model.update(child) { item in
                if let index = item.rules.groups.firstIndex(where: { $0.id == status.id }) { item.rules.groups[index].policy = policy }
            }
        }
    }
}

enum PolicyChoice: String, CaseIterable {
    case allowed, limited, blocked, always

    init(_ policy: GroupPolicy) {
        switch policy {
        case .allowed: self = .allowed
        case .limited: self = .limited
        case .blocked: self = .blocked
        case .alwaysAllowed: self = .always
        }
    }

    func policy(keeping current: GroupPolicy) -> GroupPolicy {
        switch self {
        case .allowed: .allowed
        case .limited: if case .limited = current { current } else { .limited(minutes: 60) }
        case .blocked: .blocked
        case .always: .alwaysAllowed
        }
    }
}

private struct GroupEditor: View {
    let child: ChildProfile
    @State var group: AppGroup
    @State private var search = ""
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let exists = child.rules.groups.contains { $0.id == group.id }
        let apps = model.family.installedApps(of: child.id)
        let hasTouchDevice = model.family.devices(of: child.id).contains { $0.model != .mac }
        NavigationStack {
            Form {
                Section { TextField(t("apps.name"), text: $group.name) }
                Section(t("apps.icon")) {
                    SymbolPicker(symbols: AppsView.symbols, selection: $group.symbol, color: group.tint.color)
                    TintPicker(selection: $group.tint)
                }
                if hasTouchDevice { Section { Label(t("apps.chooseOnDevice", child.name), systemImage: "ipad.and.iphone").font(.callout) } }
                if !apps.isEmpty {
                    Section(t("apps.mac")) {
                        if apps.count > 8 { TextField(t("apps.search"), text: $search) }
                        ForEach(apps.filter { search.isEmpty || $0.name.localizedStandardContains(search) }) { app in
                            Toggle(isOn: Binding { group.macApps.contains(app.bundleID) } set: { if $0 { group.macApps.insert(app.bundleID) } else { group.macApps.remove(app.bundleID) } }) {
                                HStack { AppIcon(app: app); Text(app.name) }
                            }
                        }
                    }
                }
                if exists {
                    Section {
                        ConfirmedDelete(t("common.delete"), question: t("apps.delete.ask", group.name)) {
                            model.update(child) { $0.rules.groups.removeAll { $0.id == group.id } }
                            dismiss()
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(exists ? t("apps.editTitle") : t("apps.new"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.save")) {
                        model.update(child) { item in
                            // An app belongs to one group only.
                            for index in item.rules.groups.indices where item.rules.groups[index].id != group.id { item.rules.groups[index].macApps.subtract(group.macApps) }
                            if let index = item.rules.groups.firstIndex(where: { $0.id == group.id }) { item.rules.groups[index] = group } else { item.rules.groups.append(group) }
                        }
                        dismiss()
                    }
                    .disabled(group.name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .sheetFrame(height: 620)
    }
}

struct AppIcon: View {
    let app: InstalledApp
    var body: some View {
        Group {
            if let image { image.resizable().scaledToFit() } else { SymbolTile(symbol: "app.fill", color: Theme.secondary, size: 26) }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }

    private var image: Image? {
        #if os(macOS)
        app.icon.flatMap(NSImage.init(data:)).map(Image.init(nsImage:))
        #else
        app.icon.flatMap(UIImage.init(data:)).map(Image.init(uiImage:))
        #endif
    }
}
