import KidGuardCore
import SwiftUI

enum Destination: String, CaseIterable, Identifiable {
    case home, time, apps, map, missions, requests, activity, report, settings
    var id: String { rawValue }

    @MainActor var title: String { t("nav.\(rawValue)") }
    var symbol: String {
        switch self {
        case .home: "house.fill"
        case .time: "hourglass"
        case .apps: "square.grid.2x2.fill"
        case .map: "map.fill"
        case .missions: "star.fill"
        case .requests: "tray.full.fill"
        case .activity: "clock.arrow.circlepath"
        case .report: "chart.bar.xaxis"
        case .settings: "gearshape.fill"
        }
    }
}

@MainActor @Observable
final class Router {
    var destination: Destination? = LaunchOptions.value("-screen").flatMap(Destination.init) ?? .home
    var childID: String?

    func open(_ destination: Destination, child: String? = nil) {
        if let child { childID = child }
        self.destination = destination
    }

    /// The child being looked at, falling back to the first when none was picked or it is gone.
    func child(in model: AppModel) -> ChildProfile? {
        model.children.first { $0.id == childID } ?? model.children.first
    }

    func selection(in model: AppModel) -> Binding<String?> {
        Binding { self.child(in: model)?.id } set: { self.childID = $0 }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(IntroStage.self) private var intro
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                #if os(iOS)
                if model.isDemo { DemoBanner() }
                #endif
                stage.frame(maxWidth: .infinity, maxHeight: .infinity)
                #if os(macOS)
                // The window's toolbar owns the top edge.
                if model.isDemo { DemoBanner() }
                #endif
            }
            .background(Theme.background.ignoresSafeArea())
            .opacity(intro.isPlaying ? 0.001 : 1)
            .accessibilityHidden(intro.isPlaying)

            CelebrationView()

            if intro.isPlaying { IntroView().zIndex(2) }
        }
        .animation(.easeOut(duration: 0.35), value: intro.isPlaying)
        .tint(Theme.brand)
        .environment(\.locale, model.preferences.language.locale)
        .preferredColorScheme(model.preferences.appearance.scheme)
        .animation(Theme.Motion.smooth, value: model.preferences.appearance)
        .animation(Theme.Motion.smooth, value: model.stage)
        .onChange(of: model.preferences.language) { model.languageChanged() }
        .onAppear { [router] in Notifier.shared.attach { router.open($0, child: $1) } }
        // Siri learns the children's names for "Give Matilde more time"; sample families stay out of it.
        .task(id: model.isDemo ? [] : model.children.map(\.name)) { KidGuardShortcuts.updateAppShortcutParameters() }
        .onChange(of: phase) { _, value in
            if value == .active { Task { await model.refresh() } }
        }
    }

    @ViewBuilder private var stage: some View {
        switch model.stage {
        case .welcome: WelcomeView()
        case .parent: ParentShell()
        case .joining, .awaitingParent: JoinView()
        case .childSetup: ChildSetupView()
        case .child: ChildShell()
        }
    }
}

/// Always on screen while the data is made up, with a way to see each side of the family.
struct DemoBanner: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let children = model.children, current = model.currentChild
        HStack(spacing: Theme.Space.s) {
            Label(t("demo.badge"), systemImage: "sparkles").font(.footnote.weight(.bold)).lineLimit(1)
                .accessibilityIdentifier("demo-banner")
            Spacer(minLength: Theme.Space.s)
            Settled(value: children.map(\.name) + [current?.id ?? ""]) {
                Menu {
                    Button(t("demo.parents")) { model.viewDemo(as: nil) }
                    ForEach(children) { child in Button(child.name) { model.viewDemo(as: child.id) } }
                    Divider()
                    Button(t("demo.leave")) { model.leaveDemo() }
                } label: {
                    Label(t("demo.view", current?.name ?? t("demo.parents")), systemImage: "person.2.fill").font(.footnote.weight(.semibold)).lineLimit(1)
                        .frame(minHeight: Theme.minimumTarget).contentShape(Rectangle())
                }
                #if os(macOS)
                .menuStyle(.borderlessButton)
                .fixedSize()
                #endif
                .accessibilityIdentifier("demo-menu")
            }
        }
        .padding(.horizontal, Theme.Space.l)
        // A bar like the system's own: it stops growing before it takes the screen.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .foregroundStyle(Theme.onFill)
        .tint(Theme.onFill)
        .background(Theme.brandFill.ignoresSafeArea(edges: .top))
    }
}

/// The reply to a request or an approved mission, celebrated over whatever is on screen.
struct CelebrationView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let celebration = model.celebration {
            ZStack {
                Color.black.opacity(0.35).ignoresSafeArea()
                if !isSad(celebration) { Confetti().ignoresSafeArea() }
                VStack(spacing: Theme.Space.m) {
                    Mascot(mood: isSad(celebration) ? .alert : .party).frame(width: 150, height: 150)
                    Text(title(celebration)).font(.display(.title2)).multilineTextAlignment(.center)
                    Text(detail(celebration)).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                }
                .foregroundStyle(Theme.text)
                .padding(Theme.Space.xl)
                .frame(maxWidth: 340)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.hero, style: .continuous))
                .padding(Theme.Space.xl)
                .transition(.scale(scale: 0.8).combined(with: .opacity))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isModal)
            }
            .contentShape(Rectangle())
            .onTapGesture { model.dismissCelebration() }
            .accessibilityAction { model.dismissCelebration() }
            .transition(.opacity)
        }
    }

    private func isSad(_ value: AppModel.Celebration) -> Bool { switch value { case .declined, .reviewed: true; default: false } }

    private func title(_ value: AppModel.Celebration) -> String {
        switch value {
        case .missionApproved: t("celebrate.mission")
        case .timeGranted(let minutes): t("celebrate.time", minutes)
        case .declined: t("celebrate.declined")
        case .reviewed: t("review.replied")
        }
    }

    private func detail(_ value: AppModel.Celebration) -> String {
        switch value {
        case .missionApproved(let name, let minutes): t("celebrate.mission.text", name, minutes)
        case .timeGranted: t("celebrate.time.text")
        case .declined(let message): message.isEmpty ? t("celebrate.declined.text") : message
        case .reviewed(let message): message.isEmpty ? t("review.replied.text") : message
        }
    }
}
