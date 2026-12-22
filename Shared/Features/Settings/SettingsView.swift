import KidGuardCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var protected: Protected?
    @State private var asksForPIN = false
    @State private var confirming: Protected?
    @State private var changesPIN = false
    @State private var choosesApps = false
    @State private var error: String?

    /// Actions that need the parent PIN first.
    private enum Protected: Identifiable, Equatable {
        case changePIN, eraseHistory, shortenHistory(Retention), unpair(Device), removeChild(ChildProfile), removeGuardian(Guardian), leaveFamily, eraseFamily, demo, chooseApps, permissions
        var id: String { "\(self)" }
        var needsConfirmation: Bool {
            switch self { case .changePIN, .demo, .chooseApps, .permissions: false; default: true }
        }
    }

    private var isParent: Bool { model.session.role == .parent }

    var body: some View {
        @Bindable var preferences = model.preferences
        Form {
            Section(t("settings.general")) {
                Settled(value: preferences.language) {
                    Picker(t("settings.language"), selection: $preferences.language) {
                        ForEach(AppLanguage.allCases, id: \.self) { Text(verbatim: $0.displayName).tag($0) }
                    }
                    .accessibilityIdentifier("language")
                }
                #if os(iOS)
                // A segmented picker drops its title on iOS.
                Text(t("settings.appearance")).listRowSeparator(.hidden, edges: .bottom).accessibilityHidden(true)
                #endif
                Picker(t("settings.appearance"), selection: $preferences.appearance.animation(Theme.Motion.smooth)) {
                    ForEach(Appearance.allCases, id: \.self) { Text(t("appearance.\($0.rawValue)")).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("appearance")
                Toggle(t("settings.sounds"), isOn: $preferences.sounds)
                #if os(iOS)
                Toggle(t("settings.haptics"), isOn: $preferences.haptics)
                #endif
            }
            if isParent {
                Section {
                    ForEach(AlertTopic.allCases, id: \.self) { topic in
                        Toggle(t("alerts.\(topic.rawValue)"), isOn: Binding { preferences.allows(topic) } set: { preferences.set(topic, $0) })
                    }
                } header: { Text(t("settings.alerts")) } footer: { Text(t("settings.alerts.help")) }
            }
            if isParent {
                Section(t("settings.pin")) {
                    Button(t("settings.pin.change")) { ask(.changePIN) }
                    if let name = PINVault.biometryName { Toggle(t("settings.biometrics", name), isOn: $preferences.biometrics) }
                }
                HistorySection { ask(.eraseHistory) } shorten: { ask(.shortenHistory($0)) }
                FamilySection(remove: { ask(.removeChild($0)) }, unpair: { ask(.unpair($0)) })
                GuardianSection { ask(.removeGuardian($0)) }
                ContactSection()
                if model.isGuest {
                    Section { Button(t("settings.leaveGuest"), role: .destructive) { ask(.leaveFamily) } } footer: { Text(t("settings.leaveGuest.help")) }
                } else if !model.isDemo {
                    Section { Button(t("settings.eraseFamily"), role: .destructive) { ask(.eraseFamily) } } footer: { Text(t("settings.eraseFamily.help")) }
                }
            } else if !model.isDemo {
                Section {
                    #if os(iOS)
                    Button(t("settings.chooseApps")) { ask(.chooseApps) }
                    #endif
                    if model.enforcer.protection == .needsPermission { Button(t("settings.permission")) { ask(.permissions) } }
                    Button(t("settings.leave"), role: .destructive) { ask(.leaveFamily) }
                } header: { Text(t("settings.parentsOnly")) } footer: { Text(t("settings.parentsOnly.help")) }
            }
            if !model.isDemo { DeviceStateSection() }
            Section(t("help.title")) {
                ForEach(isParent ? ["delay", "location", "remove", "mac"] : ["see", "blocked", "emergency"], id: \.self) { topic in
                    DisclosureGroup(t("help.\(topic)")) { Text(t("help.\(topic).text")).font(.callout).foregroundStyle(Theme.secondary).fixedSize(horizontal: false, vertical: true) }
                }
            }
            Section(t("settings.demo")) {
                if model.isDemo {
                    Button(t("demo.restart")) { model.enterDemo() }
                    Button(t("demo.leave")) { model.leaveDemo() }
                } else {
                    Button(t("welcome.demo")) { if isParent { confirming = .demo } else { ask(.demo) } }
                }
            }
            Section(t("settings.about")) {
                LabeledContent(t("settings.version"), value: "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""))")
                Text(verbatim: "Developed by David Arsénio Martins")
                link("https://ividi.dev/", "globe")
                link("https://github.com/VidiPT89/", "chevron.left.forwardslash.chevron.right")
                Link(destination: URL(string: "https://github.com/VidiPT89/KidGuard/blob/main/PRIVACY.md")!) { Label(t("settings.policy"), systemImage: "hand.raised.fill") }
            }
        }
        .formStyle(.grouped)
        // The number pad has no key to close it, and it covers the button below.
        .scrollDismissesKeyboard(.immediately)
        .scrollContentBackground(.hidden)
        .background(Backdrop())
        .pinPrompt(isPresented: $asksForPIN) {
            guard let action = protected else { return }
            if action.needsConfirmation { confirming = action } else { run(action) }
        }
        .confirmationDialog(question, isPresented: Binding { confirming != nil } set: { if !$0 { confirming = nil } }, titleVisibility: .visible) {
            Button(t("common.confirm"), role: confirming == .demo ? nil : .destructive) { if let confirming { run(confirming) } }
            Button(t("common.cancel"), role: .cancel) {}
        } message: { Text(confirming == .demo ? t("settings.demo.text") : t("settings.irreversible")) }
        .alert(t("common.error"), isPresented: Binding { error != nil } set: { if !$0 { error = nil } }) { Button("OK") {} } message: { Text(error ?? "") }
        .sheet(isPresented: $changesPIN) { ChangePINView() }
        #if os(iOS)
        .sheet(isPresented: $choosesApps) { AppSelectionView() }
        #endif
    }

    private func link(_ address: String, _ symbol: String) -> some View {
        Link(destination: URL(string: address)!) { Label { Text(verbatim: address) } icon: { Image(systemName: symbol) } }
    }

    private var question: String {
        switch confirming {
        case .eraseHistory: t("settings.eraseHistory.ask")
        case .shortenHistory(let retention): retention == .none ? t("settings.retention.askNone") : t("settings.retention.ask", t("retention.\(retention.rawValue)"))
        case .demo: t("settings.demo.ask")
        case .unpair(let device): t("settings.unpair.ask", device.name)
        case .removeChild(let child): t("settings.removeChild.ask", child.name)
        case .removeGuardian(let guardian): t("guardian.remove.ask", guardian.name)
        case .leaveFamily: t(isParent ? "settings.leaveGuest.ask" : "settings.leave.ask")
        case .eraseFamily: t("settings.eraseFamily.ask")
        default: ""
        }
    }

    private func ask(_ action: Protected) {
        protected = action
        asksForPIN = true
    }

    private func run(_ action: Protected) {
        confirming = nil
        switch action {
        case .changePIN: changesPIN = true
        case .eraseHistory: model.eraseLocationHistory()
        case .shortenHistory(let retention): model.setRetention(retention)
        case .unpair(let device): model.unpair(device)
        case .removeChild(let child): model.removeChild(child)
        case .removeGuardian(let guardian): model.remove(guardian)
        case .demo: model.enterDemo()
        case .chooseApps: choosesApps = true
        case .permissions: attempt { try await model.enforcer.authorize() }
        case .leaveFamily: attempt { try await model.resetDevice(eraseCloud: false) }
        case .eraseFamily: attempt { try await model.resetDevice(eraseCloud: true) }
        }
    }

    private func attempt(_ work: @escaping () async throws -> Void) {
        Task { do { try await work() } catch { self.error = error.localizedDescription } }
    }
}

// The sections that read the family are views of their own. New data arrives all the time, and redrawing the whole form
// would drop a tap or an open menu.

private struct HistorySection: View {
    let erase: () -> Void
    /// A shorter period erases history at once, so it goes through the PIN and a confirmation like erasing does.
    let shorten: (Retention) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            let retention = model.family.family.retention
            Settled(value: retention) {
                Picker(t("settings.retention"), selection: Binding { retention } set: { value in
                    if value.days < retention.days { shorten(value) } else { model.setRetention(value) }
                }) {
                    ForEach(Retention.allCases, id: \.self) { Text(t("retention.\($0.rawValue)")).tag($0) }
                }
                .accessibilityIdentifier("retention")
            }
            Button(t("settings.eraseHistory"), role: .destructive) { erase() }
        } header: { Text(t("settings.privacy")) } footer: { Text(t("settings.privacy.help")) }
    }
}

private struct FamilySection: View {
    let remove: (ChildProfile) -> Void
    let unpair: (Device) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.children.isEmpty {
            Section(t("settings.family")) {
                ForEach(model.children) { child in
                    LabeledContent(child.name) { Button(t("settings.removeChild"), role: .destructive) { remove(child) }.accessibilityLabel(t("settings.removeNamed", child.name)) }
                    ForEach(model.family.devices(of: child.id)) { device in
                        LabeledContent { Button(t("settings.unpair"), role: .destructive) { unpair(device) }.accessibilityLabel(t("settings.unpairNamed", device.name)) } label: {
                            Label(device.name, systemImage: device.symbol).foregroundStyle(Theme.secondary)
                        }
                    }
                }
            }
        }
    }
}

/// The other adults of the family. Only whoever created it can invite or remove them.
private struct GuardianSection: View {
    let remove: (Guardian) -> Void
    @Environment(AppModel.self) private var model
    @State private var isInviting = false

    var body: some View {
        let adults = model.family.sortedGuardians.filter { model.family.trustedAdults[$0.id] != nil }
        Section {
            ForEach(adults) { adult in
                LabeledContent {
                    if !model.isGuest { Button(t("settings.removeChild"), role: .destructive) { remove(adult) }.accessibilityLabel(t("settings.removeNamed", adult.name)) }
                } label: { Label(adult.name, systemImage: "person.fill") }
            }
            if !model.isGuest {
                // On the section itself the sheet would belong to every row and never open.
                Button(t("guardian.invite")) { isInviting = true }.accessibilityIdentifier("invite-guardian")
                    .sheet(isPresented: $isInviting) { PairingView(child: nil) }
            }
        } header: { Text(t("guardian.title")) } footer: { Text(t(model.isGuest ? "guardian.guest.help" : "guardian.help")) }
    }
}

private struct ContactSection: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var phone = ""

    var body: some View {
        let contact = TrustedContact(name: name.trimmingCharacters(in: .whitespacesAndNewlines), phone: phone.trimmingCharacters(in: .whitespacesAndNewlines))
        Section {
            ForEach(model.family.family.contacts ?? []) { item in
                LabeledContent {
                    ConfirmedDelete(t("settings.removeChild"), question: t("contacts.remove.ask", item.name)) { model.updateFamily { $0.contacts?.removeAll { $0.id == item.id } } }
                        .accessibilityLabel(t("settings.removeNamed", item.name))
                } label: {
                    Text(item.name)
                    Text(verbatim: item.phone)
                }
            }
            TextField(t("contacts.name"), text: $name).accessibilityLabel(t("contacts.name")).accessibilityIdentifier("contact-name")
            TextField(t("contacts.phone"), text: $phone).accessibilityLabel(t("contacts.phone")).accessibilityIdentifier("contact-phone")
                #if os(iOS)
                .keyboardType(.phonePad)
                #endif
            Button(t("contacts.add")) {
                model.updateFamily { $0.contacts = ($0.contacts ?? []) + [contact] }
                (name, phone) = ("", "")
            }
            .disabled(contact.name.isEmpty || contact.dialled == nil)
            .accessibilityIdentifier("contact-add")
        } header: { Text(t("contacts.title")) } footer: { Text(t("contacts.help")) }
    }
}

/// What this device is allowed to do, and the way to fix what is missing.
private struct DeviceStateSection: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var notifies: Bool?

    var body: some View {
        let isChild = model.session.role == .child
        let location = model.location.isAuthorized
        Section {
            if let notifies { row(t("device.notifications"), notifies) }
            if isChild {
                row(t("device.location"), location)
                row(t("device.rules"), model.enforcer.protection != .needsPermission)
            }
            if notifies == false || (isChild && !location) {
                Button(t("device.open")) { if let url = Self.settings { openURL(url) } }
            }
        } header: { Text(t("device.title")) }
        .task(id: phase) { notifies = await Notifier.shared.isAuthorized() }
    }

    private static var settings: URL? {
        #if os(iOS)
        URL(string: UIApplication.openSettingsURLString)
        #else
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy")
        #endif
    }

    private func row(_ title: String, _ isOn: Bool) -> some View {
        LabeledContent(title) {
            Label(t(isOn ? "device.on" : "device.off"), systemImage: isOn ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(isOn ? Theme.good : Theme.danger)
        }
    }
}

private struct ChangePINView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Text(t("settings.pin.change")).font(.display(.title2))
            NewPINForm(isWorking: isWorking) { pin in
                isWorking = true
                Task {
                    let record = await Task.detached { PINRecord(secret: pin) }.value
                    model.updateFamily { $0.pin = record }
                    dismiss()
                }
            }
            Button(t("common.cancel")) { dismiss() }.buttonStyle(SoftButton())
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: 420, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background(Backdrop())
        .foregroundStyle(Theme.text)
        .sheetFrame(width: 420, height: 400)
    }
}
