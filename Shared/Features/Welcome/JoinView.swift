import KidGuardCore
import SwiftUI

/// A child's device or another adult joining the family: open the invitation, type the code, wait for the parent.
struct JoinView: View {
    @Environment(AppModel.self) private var model
    @State private var link = ""
    @State private var code = ""
    @State private var childID: String?
    @State private var name = ""
    @State private var error: String?
    @State private var isWorking = false
    @State private var isScanning = false

    var body: some View {
        Screen(width: 480) {
            VStack(spacing: Theme.Space.l) {
                Mascot(mood: .happy).frame(width: 130, height: 130)
                if model.stage == .awaitingParent {
                    title("join.wait.title", model.isGuest ? "join.wait.guardian" : "join.wait.text")
                    ProgressView().controlSize(.large)
                    Button(t("common.refresh")) { Task { await model.refresh() } }.buttonStyle(SoftButton())
                } else if model.isGuest ? !model.hasFamily : model.children.isEmpty {
                    title("join.title", model.isGuest ? "join.guardian.text" : "join.text")
                    #if os(iOS)
                    Button { isScanning = true } label: { Label(t("join.scan"), systemImage: "qrcode.viewfinder") }.buttonStyle(PrimaryButton())
                    #endif
                    field(t("join.link"), $link)
                    Button { open(link) } label: { if isWorking { ProgressView() } else { Text(t("join.open")) } }
                        .buttonStyle(PrimaryButton())
                        .disabled(isWorking || URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines))?.scheme != "https")
                } else {
                    title("join.code.title", "join.code.text")
                    if model.isGuest { field(t("join.name"), $name) } else { ChildPicker(children: model.children, selection: $childID) }
                    field(t("join.code"), $code)
                        .onChange(of: code) { _, value in
                            let clean = PairingCode.normalise(value)
                            if clean != value { code = clean }
                        }
                    Button { model.wasRefused = false; identify() } label: { if isWorking { ProgressView() } else { Text(t("common.continue")) } }
                        .buttonStyle(PrimaryButton())
                        .disabled(isWorking || code.count != 6 || (model.isGuest ? cleanName.isEmpty : chosen == nil))
                }
                if let message { Text(message).font(.footnote).foregroundStyle(Theme.danger).multilineTextAlignment(.center) }
                Button(t("common.cancel")) { model.cancelJoining() }.buttonStyle(SoftButton())
            }
            .frame(maxWidth: .infinity)
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $isScanning) {
            QRScannerView { text in
                isScanning = false
                open(text)
            }
        }
        #endif
    }

    private var chosen: String? { childID ?? (model.children.count == 1 ? model.children.first?.id : nil) }

    private var cleanName: String { String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }

    private var message: String? {
        if let error { return error }
        if model.wasRefused { return t("join.refused") }
        switch model.syncStatus {
        case .noAccount: return t("sync.noAccount")
        case .offline: return t("sync.offline")
        case .failed(let text): return text
        default: return nil
        }
    }

    private func title(_ title: String, _ text: String) -> some View {
        VStack(spacing: Theme.Space.s) {
            Text(t(title)).font(.display(.title)).multilineTextAlignment(.center)
            Text(t(text)).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
        }
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.plain)
            .autocorrectionDisabled()
            .multilineTextAlignment(.center)
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 50)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.text.opacity(0.15)))
    }

    private func open(_ text: String) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)), url.host()?.hasSuffix("icloud.com") == true else {
            error = t("join.badLink")
            return
        }
        error = nil
        isWorking = true
        Task {
            do { try await model.join(url) } catch { self.error = t("join.failed", error.localizedDescription) }
            isWorking = false
        }
    }

    private func identify() {
        guard model.isGuest || chosen != nil else { return }
        isWorking = true
        Task {
            let accepted = if let chosen, !model.isGuest {
                await model.identify(as: chosen, code: code, deviceName: DeviceInfo.name)
            } else {
                await model.identify(asGuardian: cleanName, code: code)
            }
            error = accepted ? nil : t("join.badCode")
            isWorking = false
        }
    }
}

/// Permissions on the child's device, one at a time, each explained before the system asks.
struct ChildSetupView: View {
    @Environment(AppModel.self) private var model
    @State private var step = Step.time
    @State private var error: String?
    @State private var asksForPIN = false
    @State private var choosesApps = false

    enum Step: Int, CaseIterable { case time, location, notifications, apps }

    var body: some View {
        Screen(width: 480) {
            VStack(spacing: Theme.Space.l) {
                Mascot(mood: step == .apps ? .party : .happy).frame(width: 130, height: 130)
                HStack(spacing: 6) {
                    ForEach(Step.allCases, id: \.self) { item in
                        Capsule().fill(item.rawValue <= step.rawValue ? Theme.brand : Theme.text.opacity(0.15)).frame(width: 34, height: 6)
                    }
                }
                .accessibilityHidden(true)
                switch step {
                case .time:
                    #if os(iOS)
                    page("childSetup.time.title", "childSetup.time.text", "childSetup.time.allow") {
                        do {
                            try await model.enforcer.authorize()
                            next()
                        } catch { self.error = t("childSetup.time.failed", error.localizedDescription) }
                    }
                    #else
                    if MacAccount.isAdministrator {
                        VStack(alignment: .leading, spacing: Theme.Space.s) {
                            Label(t("mac.admin.title"), systemImage: "exclamationmark.shield.fill").font(.display(.headline)).foregroundStyle(Theme.danger)
                            Text(t("mac.admin.text")).font(.callout)
                            Text(t("mac.admin.steps")).font(.callout).foregroundStyle(Theme.secondary)
                            Button(t("mac.admin.open")) {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.Users-Groups-Settings.extension") { NSWorkspace.shared.open(url) }
                            }
                            .buttonStyle(SoftButton())
                        }
                        .card()
                    } else {
                        Label(t("mac.standard"), systemImage: "checkmark.shield.fill").foregroundStyle(Theme.good).card()
                    }
                    page("childSetup.mac.title", "childSetup.mac.text", "childSetup.mac.allow") {
                        do {
                            try await model.enforcer.authorize()
                            next()
                        } catch { self.error = t("childSetup.mac.failed", error.localizedDescription) }
                    }
                    #endif
                case .location:
                    page("childSetup.location.title", "childSetup.location.text", "childSetup.location.allow") {
                        model.location.requestAuthorization()
                        next()
                    }
                case .notifications:
                    page("childSetup.notify.title", "childSetup.notify.text", "childSetup.notify.allow") {
                        _ = await Notifier.shared.requestAuthorization()
                        #if os(iOS)
                        // The second round is what offers "Always".
                        model.location.requestAuthorization()
                        #endif
                        next()
                    }
                case .apps:
                    #if os(iOS)
                    page("childSetup.apps.title", "childSetup.apps.text", "childSetup.apps.choose") { asksForPIN = true }
                    #else
                    page("childSetup.done.title", "childSetup.done.mac", "childSetup.finish") { model.finishChildSetup() }
                    #endif
                }
                if let error { Text(error).font(.footnote).foregroundStyle(Theme.danger).multilineTextAlignment(.center) }
                if step != .apps || DeviceInfo.model != .mac {
                    Button(t("setup.later")) { step == .apps ? model.finishChildSetup() : next() }.buttonStyle(SoftButton())
                }
            }
            .frame(maxWidth: .infinity)
        }
        .onAppear { model.prepareEnforcer() }
        .pinPrompt(isPresented: $asksForPIN) { choosesApps = true }
        #if os(iOS)
        .sheet(isPresented: $choosesApps, onDismiss: { model.finishChildSetup() }) { AppSelectionView() }
        #endif
    }

    private func next() {
        error = nil
        withAnimation(Theme.Motion.smooth) { step = Step(rawValue: step.rawValue + 1) ?? .apps }
    }

    private func page(_ title: String, _ text: String, _ button: String, action: @escaping () async -> Void) -> some View {
        VStack(spacing: Theme.Space.m) {
            Text(t(title)).font(.display(.title)).multilineTextAlignment(.center)
            Text(t(text)).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            Button(t(button)) { Task { await action() } }.buttonStyle(PrimaryButton())
        }
    }
}
