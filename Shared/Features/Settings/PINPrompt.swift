import KidGuardCore
import SwiftUI

extension View {
    /// Asks for the parent PIN, or Face ID and Touch ID on the parent's own device, before running `action`.
    func pinPrompt(isPresented: Binding<Bool>, action: @escaping () -> Void) -> some View {
        modifier(PINPromptModifier(isPresented: isPresented, action: action))
    }
}

private struct PINPromptModifier: ViewModifier {
    @Binding var isPresented: Bool
    let action: () -> Void
    @State private var accepted = false

    func body(content: Content) -> some View {
        content.sheet(isPresented: $isPresented, onDismiss: {
            // Runs after the sheet is gone, so that the action can present something of its own.
            guard accepted else { return }
            accepted = false
            action()
        }) {
            PINPromptView {
                accepted = true
                isPresented = false
            }
        }
    }
}

struct PINPromptView: View {
    let onSuccess: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var pin = ""
    @State private var message: String?
    @State private var shakes = 0
    @State private var isWorking = false
    @FocusState private var isFocused: Bool

    private var canUseBiometrics: Bool {
        model.session.role == .parent && !model.isDemo && model.preferences.biometrics && PINVault.biometryName != nil
    }

    var body: some View {
        VStack(spacing: Theme.Space.l) {
            Mascot(mood: .alert).frame(width: 110, height: 110)
            Text(t("pin.title")).font(.display(.title2))
            Text(model.isDemo ? t("pin.demo", DemoFamily.pin) : t("pin.text")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            PINField(title: t("pin.field"), text: $pin)
                .focused($isFocused)
                .accessibilityIdentifier("pin-field")
                .onSubmit(check)
                .modifier(Shake(count: CGFloat(shakes)))
            if let message { Text(message).font(.footnote).foregroundStyle(Theme.danger).multilineTextAlignment(.center) }
            Button { check() } label: { if isWorking { ProgressView() } else { Text(t("common.continue")) } }
                .buttonStyle(PrimaryButton())
                .disabled(!PINRecord.isValid(pin) || isWorking)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("pin-continue")
            if canUseBiometrics, let name = PINVault.biometryName {
                Button(t("pin.biometrics", name)) { Task { await tryBiometrics() } }.buttonStyle(SoftButton())
            }
            Button(t("common.cancel")) { dismiss() }.buttonStyle(SoftButton()).keyboardShortcut(.cancelAction)
        }
        .padding(Theme.Space.xl)
        .frame(maxWidth: 420, maxHeight: .infinity)
        .frame(maxWidth: .infinity)
        .background(Backdrop())
        .foregroundStyle(Theme.text)
        .sheetFrame(width: 420, height: 520)
        .task {
            if canUseBiometrics { await tryBiometrics() } else { isFocused = true }
        }
    }

    private func tryBiometrics() async {
        if await model.vault.biometricCheck(reason: t("pin.reason")) { onSuccess() } else { isFocused = true }
    }

    private func check() {
        guard PINRecord.isValid(pin), !isWorking else { return }
        isWorking = true
        Task {
            let outcome = await model.vault.check(pin)
            isWorking = false
            switch outcome {
            case .accepted:
                Feedback.play(.success)
                onSuccess()
            case .wrong: refuse(t("pin.wrong"))
            case .locked(let wait): refuse(t("pin.locked", Strings.duration(max(1, Int((wait / 60).rounded(.up))))))
            }
        }
    }

    private func refuse(_ text: String) {
        Feedback.play(.warning)
        message = text
        pin = ""
        withAnimation(.linear(duration: 0.35)) { shakes += 1 }
    }
}

private struct Shake: GeometryEffect {
    var count: CGFloat
    var animatableData: CGFloat { get { count } set { count = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(count * .pi * 4), y: 0))
    }
}
