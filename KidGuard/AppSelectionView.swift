import DeviceActivity
import FamilyControls
import KidGuardCore
import SwiftUI

/// Chooses, on the child's own device, which apps belong to each of the parent's groups.
struct AppSelectionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selections = ScreenTimeRules.selections
    @State private var editing: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.currentChild?.rules.groups ?? []) { group in
                        let selection = selections[group.id]
                        let count = (selection?.applicationTokens.count ?? 0) + (selection?.categoryTokens.count ?? 0) + (selection?.webDomainTokens.count ?? 0)
                        Button { editing = group.id } label: {
                            HStack(spacing: Theme.Space.m) {
                                SymbolTile(symbol: group.symbol, color: group.tint.color)
                                Text(group.name).foregroundStyle(Theme.text)
                                Spacer()
                                Text(count == 0 ? t("select.none") : t("select.count", count)).foregroundStyle(Theme.secondary)
                            }
                        }
                    }
                } footer: { Text(t("select.help")) }
            }
            .navigationTitle(t("select.title"))
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(t("common.done")) { save(); dismiss() } } }
            .familyActivityPicker(isPresented: Binding { editing != nil } set: { if !$0 { editing = nil; save() } }, selection: Binding {
                editing.flatMap { selections[$0] } ?? FamilyActivitySelection()
            } set: { if let editing { selections[editing] = $0 } })
        }
    }

    private func save() {
        ScreenTimeRules.selections = selections
        ScreenTimeRules.applyShields()
        try? ScreenTimeRules.startMonitoring()
    }
}

extension DeviceActivityReport.Context {
    static let today = Self("today")
}

struct AppUseView: View {
    var body: some View {
        NavigationStack {
            DeviceActivityReport(.today, filter: DeviceActivityFilter(segment: .daily(during: Calendar.current.dateInterval(of: .day, for: Date()) ?? DateInterval())))
                .background(Backdrop())
                .navigationTitle(t("child.use"))
                .inlineTitle()
                .closeButton()
        }
    }
}
