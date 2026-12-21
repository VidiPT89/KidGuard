import KidGuardCore
import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var isCreatingParent = false
    @State private var needsSignedBuild = false

    /// Without signing there is no iCloud to set up; UI tests still walk through the screens.
    private var opensSetup: Bool { model.canUseRealServices || LaunchOptions.uiTesting }

    var body: some View {
        ScrollView {
            VStack(spacing: Theme.Space.xl) {
                LandingShield(width: 92).padding(.top, Theme.Space.xl)
                VStack(spacing: Theme.Space.s) {
                    Text(t("welcome.title")).font(.display(.largeTitle, .heavy)).multilineTextAlignment(.center)
                    Text(t("welcome.subtitle")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                }
                VStack(spacing: Theme.Space.m) {
                    choice("welcome.parent", "welcome.parent.text", "figure.2.and.child.holdinghands", Theme.brand, id: "role-parent") {
                        if opensSetup { isCreatingParent = true } else { needsSignedBuild = true }
                    }
                    choice("welcome.child", "welcome.child.text", "ipad.and.iphone", Theme.trust, id: "role-child") {
                        if opensSetup { model.startJoining() } else { needsSignedBuild = true }
                    }
                }
                Button { if opensSetup { model.startJoining(asGuardian: true) } else { needsSignedBuild = true } } label: {
                    Label(t("welcome.guardian"), systemImage: "person.badge.plus")
                }
                .buttonStyle(SoftButton(color: Theme.trust))
                .accessibilityIdentifier("role-guardian")
                Button { withAnimation(Theme.Motion.smooth) { model.enterDemo() } } label: {
                    Label(t("welcome.demo"), systemImage: "sparkles")
                }
                .buttonStyle(SoftButton())
                .accessibilityIdentifier("role-demo")
                Text(t("welcome.honest")).font(.footnote).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: 520)
            .padding(Theme.Space.xl)
            .frame(maxWidth: .infinity)
        }
        .background(Backdrop())
        .foregroundStyle(Theme.text)
        .sheet(isPresented: $isCreatingParent) { ParentSetupView() }
        .alert(t("unsigned.title"), isPresented: $needsSignedBuild) {
            Button(t("welcome.demo")) { model.enterDemo() }
            Button(t("common.cancel"), role: .cancel) {}
        } message: { Text(t("unsigned.text")) }
    }

    private func choice(_ title: String, _ text: String, _ symbol: String, _ color: Color, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Row(spacing: Theme.Space.l) {
                SymbolTile(symbol: symbol, color: color, size: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t(title)).font(.display(.headline))
                    Text(t(text)).font(.subheadline).foregroundStyle(Theme.secondary).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// Chooses the parent PIN and asks for notifications, explaining each first.
struct ParentSetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var step = 0
    @State private var isWorking = false

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            if step == 0 {
                Mascot(mood: .alert).frame(width: 110, height: 110)
                Text(t("setup.pin.title")).font(.display(.title2)).multilineTextAlignment(.center)
                Text(t("setup.pin.text")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                NewPINForm(isWorking: isWorking) { pin in
                    isWorking = true
                    Task {
                        await model.becomeParent(pin: pin)
                        isWorking = false
                        withAnimation(Theme.Motion.smooth) { step = 1 }
                    }
                }
            } else {
                Mascot(mood: .happy).frame(width: 110, height: 110)
                Text(t("setup.notify.title")).font(.display(.title2)).multilineTextAlignment(.center)
                Text(t("setup.notify.text")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                Button(t("setup.notify.allow")) {
                    Task { _ = await Notifier.shared.requestAuthorization(); dismiss() }
                }
                .buttonStyle(PrimaryButton())
                Button(t("setup.later")) { dismiss() }.buttonStyle(SoftButton())
            }
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: 440, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background(Backdrop())
        .foregroundStyle(Theme.text)
        .interactiveDismissDisabled(isWorking)
        .sheetFrame()
    }
}

struct NewPINForm: View {
    var isWorking = false
    let save: (String) -> Void
    @State private var pin = ""
    @State private var again = ""

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            PINField(title: t("pin.new"), text: $pin).accessibilityIdentifier("pin-new")
            PINField(title: t("pin.repeat"), text: $again).accessibilityIdentifier("pin-repeat")
            if !again.isEmpty, again.count >= pin.count, again != pin {
                Text(t("pin.mismatch")).font(.footnote).foregroundStyle(Theme.danger)
            }
            Button { save(pin) } label: {
                if isWorking { ProgressView() } else { Text(t("pin.save")) }
            }
            .buttonStyle(PrimaryButton())
            .disabled(!PINRecord.isValid(pin) || pin != again || isWorking)
        }
    }
}

struct PINField: View {
    let title: String
    @Binding var text: String

    var body: some View {
        SecureField(title, text: $text)
            .textFieldStyle(.plain)
            .font(.display(.title2))
            .multilineTextAlignment(.center)
            #if os(iOS)
            .keyboardType(.numberPad)
            .textContentType(.oneTimeCode)
            #endif
            .padding(.horizontal, Theme.Space.l)
            .frame(minHeight: 54)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.text.opacity(0.15)))
            .onChange(of: text) { _, value in
                let clean = String(value.filter { $0.isASCII && $0.isNumber }.prefix(6))
                if clean != value { text = clean }
            }
    }
}
