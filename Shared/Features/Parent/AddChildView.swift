import CoreImage.CIFilterBuiltins
import KidGuardCore
import SwiftUI

struct AddChildView: View {
    let done: (ChildProfile) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var age = 9
    @State private var style: ChildProfile.Style = .child
    @State private var tint: Tint = .amber
    @State private var created: ChildProfile?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack { Spacer(); Avatar(name: name.isEmpty ? "?" : name, tint: tint, size: 84); Spacer() }
                    TextField(t("child.name"), text: $name)
                    Stepper(t("child.age", age), value: $age, in: 3...17)
                }
                Section(t("child.colour")) { TintPicker(selection: $tint) }
                Section {
                    Picker(t("child.style"), selection: $style) {
                        Text(t("child.style.child")).tag(ChildProfile.Style.child)
                        Text(t("child.style.teen")).tag(ChildProfile.Style.teen)
                    }
                    .pickerStyle(.segmented)
                } footer: { Text(t("child.style.help")) }
            }
            .formStyle(.grouped)
            .navigationTitle(t("child.add"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.add")) {
                        created = model.addChild(name: name.trimmingCharacters(in: .whitespaces), age: age, style: style, tint: tint)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onChange(of: age) { _, value in style = value >= 13 ? .teen : .child }
        .onDisappear { if let created { done(created) } }
        .sheetFrame()
    }
}

struct TintPicker: View {
    @Binding var selection: Tint
    var body: some View {
        FlowLayout(spacing: Theme.Space.s) {
            ForEach(Tint.allCases, id: \.self) { tint in
                Button { selection = tint } label: {
                    Circle().fill(Color(hex: Palette.pair(for: tint).light).gradient).frame(width: 32, height: 32)
                        .overlay { if tint == selection { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } }
                        .frame(width: Theme.minimumTarget, height: Theme.minimumTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t("tint.\(tint.rawValue)"))
                .accessibilityAddTraits(tint == selection ? .isSelected : [])
            }
        }
    }
}

struct SymbolPicker: View {
    let symbols: [String]
    @Binding var selection: String
    var color: Color = Theme.brand

    var body: some View {
        FlowLayout(spacing: Theme.Space.s) {
            ForEach(symbols, id: \.self) { symbol in
                Button { selection = symbol } label: {
                    SymbolTile(symbol: symbol, color: symbol == selection ? color : Theme.secondary, size: Theme.minimumTarget)
                        .overlay { if symbol == selection { RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(color, lineWidth: 2) } }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Image(systemName: symbol)))
                .accessibilityAddTraits(symbol == selection ? .isSelected : [])
            }
        }
    }
}

/// The invitation for a child's device or, with no child, for another adult: a QR code to scan and a short code to type.
struct PairingView: View {
    let child: ChildProfile?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var code = PairingCode.make()
    @State private var link: URL?
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Screen(width: 460) {
                VStack(spacing: Theme.Space.l) {
                    Text(child.map { t("pair.title", $0.name) } ?? t("guardian.invite")).font(.display(.title2)).multilineTextAlignment(.center)
                    if model.isGuest {
                        EmptyState(mood: .alert, title: t("pair.guest.title"), message: t("pair.guest.text"))
                    } else if model.isDemo {
                        EmptyState(mood: .alert, title: t("pair.demo.title"), message: t("pair.demo.text"))
                    } else {
                        Text(t(child == nil ? "guardian.invite.text" : "pair.text")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                        Group {
                            if let link, let image = Self.qr(link.absoluteString) {
                                Image(decorative: image, scale: 1).interpolation(.none).resizable().scaledToFit()
                                    .padding(Theme.Space.m).background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                                    .accessibilityElement().accessibilityLabel(t("pair.qr"))
                            } else if error == nil {
                                ProgressView().controlSize(.large)
                            }
                        }
                        .frame(width: 230, height: link == nil && error != nil ? 0 : 230)
                        if link != nil {
                            Text(t("pair.code")).font(.subheadline).foregroundStyle(Theme.secondary)
                            Text(verbatim: "\(code.prefix(3)) \(code.suffix(3))")
                                .font(.system(.largeTitle, design: .monospaced, weight: .heavy)).foregroundStyle(Theme.brand)
                                .accessibilityLabel(code.map(String.init).joined(separator: " "))
                        }
                        if let link { ShareLink(item: link) { Label(t("pair.share"), systemImage: "square.and.arrow.up") }.buttonStyle(SoftButton()) }
                        if let error {
                            Text(error).foregroundStyle(Theme.danger).multilineTextAlignment(.center)
                            Button(t("common.retry")) { Task { await prepare() } }.buttonStyle(SoftButton())
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(t("common.done")) { dismiss() } } }
        }
        .task { await prepare() }
        .sheetFrame(height: 640)
    }

    private func prepare() async {
        guard !model.isDemo, !model.isGuest else { return }
        error = nil
        do { link = try await model.invitation(code: code) } catch { self.error = t("pair.failed", error.localizedDescription) }
    }

    private static func qr(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
}
