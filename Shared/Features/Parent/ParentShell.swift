import KidGuardCore
import SwiftUI

/// Tabs on iPhone; a sidebar with room for everything on iPad and Mac.
struct ParentShell: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var width
    #endif

    private static let tabs: [Destination] = [.home, .time, .map, .missions, .requests]

    var body: some View {
        @Bindable var router = router
        #if os(iOS)
        if width == .compact { tabs } else { split }
        #else
        split
        #endif
    }

    private var split: some View {
        @Bindable var router = router
        return NavigationSplitView {
            List(Destination.allCases, selection: $router.destination) { item in
                Label(item.title, systemImage: item.symbol)
                    .badge(badge(item))
                    .tag(item)
                    .accessibilityIdentifier("nav-\(item.rawValue)")
            }
            .navigationTitle("KidGuard")
            #if os(macOS)
            .navigationSplitViewColumnWidth(min: 190, ideal: 220)
            #endif
            .safeAreaInset(edge: .bottom) {
                SyncFooter().padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
                    .background { if typeSize.isAccessibilitySize { Rectangle().fill(.bar) } }
            }
        } detail: {
            NavigationStack { screen(router.destination ?? .home) }
                .id(router.destination)
        }
    }

    #if os(iOS)
    private var tabs: some View {
        // Screens without a tab of their own open on top of Home.
        let selection = Binding<Destination> {
            let current = router.destination ?? .home
            return Self.tabs.contains(current) ? current : current == .apps ? .time : .home
        } set: { router.destination = $0 }
        return TabView(selection: selection) {
            ForEach(Self.tabs) { item in
                NavigationStack {
                    screen(item)
                        .navigationDestination(isPresented: Binding {
                            guard let current = router.destination, !Self.tabs.contains(current) else { return false }
                            return item == (current == .apps ? .time : .home)
                        } set: { if !$0 { router.destination = item } }) {
                            screen(router.destination ?? .settings)
                        }
                }
                .tabItem { Label(item.title, systemImage: item.symbol) }
                .badge(badge(item))
                .tag(item)
            }
        }
    }
    #endif

    @ViewBuilder private func screen(_ item: Destination) -> some View {
        Group {
            switch item {
            case .home: HomeView()
            case .time: ScreenTimeView()
            case .apps: AppsView()
            case .map: FamilyMapView()
            case .missions: MissionsView()
            case .requests: RequestsView()
            case .activity: ActivityView()
            case .report: WeeklyReportView()
            case .settings: SettingsView()
            }
        }
        .navigationTitle(item == .home ? "KidGuard" : item.title)
        .inlineTitle()
    }

    private func badge(_ item: Destination) -> Int {
        switch item {
        case .requests: model.pendingRequests.count
        case .missions: model.waitingMissions.count
        default: 0
        }
    }
}

struct SyncFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Button { Task { await model.refresh() } } label: {
            Label(text, systemImage: symbol)
                .font(.caption)
                .foregroundStyle(isProblem ? Theme.danger : Theme.secondary)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(t("common.refresh"))
        .accessibilityHint(t("common.refresh"))
    }

    private var isProblem: Bool {
        switch model.syncStatus { case .idle, .syncing: false; default: true }
    }

    private var symbol: String {
        switch model.syncStatus {
        case .idle: "arrow.clockwise"
        case .syncing: "arrow.triangle.2.circlepath"
        case .offline: "wifi.slash"
        default: "exclamationmark.icloud"
        }
    }

    private var text: String {
        switch model.syncStatus {
        case .idle: model.lastSync.map { t("sync.updated", Format.ago($0, now: model.now)) } ?? t("sync.never")
        case .syncing: t("sync.syncing")
        case .offline: t("sync.offline")
        case .noAccount: t("sync.noAccount")
        case .unavailable: t("sync.unavailable")
        case .failed: t("sync.failed")
        }
    }
}
