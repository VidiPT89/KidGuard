import KidGuardCore
import SwiftUI

struct MenuBarPanel: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            HStack {
                ShieldMark().frame(width: 20)
                Text(verbatim: "KidGuard").font(.display(.headline))
                Spacer()
                if model.isDemo { Text(t("demo.badge")).font(.caption.weight(.bold)).foregroundStyle(Theme.brand) }
            }
            if model.stage == .parent {
                if model.children.isEmpty { Text(t("home.empty.title")).foregroundStyle(Theme.secondary) }
                ForEach(model.children) { row($0) }
                if !model.pendingRequests.isEmpty {
                    Button { open(.requests) } label: { Label(t("home.requests", model.pendingRequests.count), systemImage: Destination.requests.symbol) }
                        .buttonStyle(SoftButton(isWide: true))
                }
                SyncFooter()
            } else if model.stage == .child, let child = model.currentChild {
                let status = model.status(of: child)
                Text(status.isBlocked ? StatusLook(status).title : status.remaining.map { t("menu.left", Strings.duration($0)) } ?? t("time.noLimitToday")).font(.display(.title3))
                Text(t("menu.active")).font(.footnote).foregroundStyle(Theme.secondary)
            } else {
                Text(t("menu.setup")).foregroundStyle(Theme.secondary)
            }
            Divider()
            HStack {
                Button(t("menu.open")) { open(nil) }
                Spacer()
                Button(t("menu.quit")) {
                    if model.stage == .child, !model.isDemo { open(nil) }
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(Theme.Space.l)
        .frame(width: 330)
        .background(Theme.background)
        .foregroundStyle(Theme.text)
    }

    private func open(_ destination: Destination?) {
        if let destination { router.open(destination) }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    private func row(_ child: ChildProfile) -> some View {
        let status = model.status(of: child)
        let look = StatusLook(status)
        let isPaused = if case .paused = status.state { true } else { false }
        return VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(spacing: Theme.Space.s) {
                Avatar(name: child.name, tint: child.tint, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(child.name).font(.headline)
                    Label(look.title, systemImage: look.symbol).font(.caption).foregroundStyle(look.color)
                }
                Spacer()
                Text(status.remaining.map(Strings.duration) ?? "∞").font(.display(.headline)).monospacedDigit()
            }
            HStack(spacing: Theme.Space.s) {
                PauseButton(child: child, isPaused: isPaused)
                Button { model.give(15, to: child.id) } label: { Text(verbatim: "+15 min") }.buttonStyle(SoftButton(color: Theme.good, isWide: true))
            }
        }
        .padding(Theme.Space.m)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
