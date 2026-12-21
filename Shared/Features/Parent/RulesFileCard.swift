import KidGuardCore
import SwiftUI
import UniformTypeIdentifiers

private struct RulesDocument: FileDocument {
    static let readableContentTypes = [UTType.json]
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// Saves a child's rules to a file, or replaces them with the ones in a file.
struct RulesFileCard: View {
    let child: ChildProfile
    @Environment(AppModel.self) private var model
    @State private var document: RulesDocument?
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var incoming: RulesFile?
    @State private var asksForPIN = false
    @State private var isConfirming = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            SectionTitle(t("rulesFile.title"))
            Text(t("rulesFile.text")).font(.subheadline).foregroundStyle(Theme.secondary)
            Row(spacing: Theme.Space.s) {
                Button {
                    do {
                        document = RulesDocument(data: try RulesFile(child.rules).encoded())
                        isExporting = true
                    } catch { self.error = error.localizedDescription }
                } label: { Label(t("rulesFile.export"), systemImage: "square.and.arrow.up") }
                    .buttonStyle(SoftButton(isWide: true))
                    .fileExporter(isPresented: $isExporting, document: document, contentType: .json, defaultFilename: "KidGuard") { result in
                        if case .failure(let failure) = result { error = failure.localizedDescription }
                    }
                Button { isImporting = true } label: { Label(t("rulesFile.import"), systemImage: "square.and.arrow.down") }
                    .buttonStyle(SoftButton(isWide: true))
                    .fileImporter(isPresented: $isImporting, allowedContentTypes: [.json], onCompletion: read)
            }
        }
        .card()
        .pinPrompt(isPresented: $asksForPIN) { isConfirming = true }
        .confirmationDialog(t("rulesFile.confirm", child.name), isPresented: $isConfirming, titleVisibility: .visible) {
            Button(t("rulesFile.replace"), role: .destructive) {
                if let incoming { model.update(child) { $0.rules = incoming.applied(to: $0.rules) } }
                incoming = nil
                Feedback.play(.success)
            }
            Button(t("common.cancel"), role: .cancel) { incoming = nil }
        } message: { Text(t("rulesFile.summary", incoming?.schedules.count ?? 0, incoming?.groups.count ?? 0)) }
        .alert(t("common.error"), isPresented: Binding { error != nil } set: { if !$0 { error = nil } }) { Button("OK") {} } message: { Text(error ?? "") }
    }

    private func read(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            incoming = try RulesFile(data: try Data(contentsOf: url))
            asksForPIN = true
        } catch RulesFile.Problem.newerVersion {
            error = t("rulesFile.newer")
        } catch RulesFile.Problem.unreadable {
            error = t("rulesFile.unreadable")
        } catch {
            self.error = error.localizedDescription
        }
    }
}
