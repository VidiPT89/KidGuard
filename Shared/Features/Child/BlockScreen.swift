import KidGuardCore
import SwiftUI

/// Covers a child's Mac when time is up. iPhone and iPad show the system's own shield, dressed by the Shield extension.
struct BlockScreen: View {
    let state: RuleStatus.State
    /// Only one screen carries the controls when there are several.
    let isMain: Bool
    var allowedApps: [String] = []
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isClosed = false
    @State private var isAsking = false
    @State private var reason = ""
    @State private var askedAt: Date?

    var body: some View {
        ZStack {
            Backdrop(tint: isBedtime ? Theme.trust : Theme.flame)
            VStack(spacing: Theme.Space.l) {
                ZStack(alignment: .bottomTrailing) {
                    Mascot(mood: isBedtime ? .asleep : .alert).frame(width: 190, height: 190)
                    Padlock(isClosed: isClosed).frame(width: 58, height: 70)
                }
                Text(t("block.title")).font(.display(.largeTitle, .heavy)).multilineTextAlignment(.center)
                Text(text).font(.title3).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                if isMain { controls }
            }
            .frame(maxWidth: 460)
            .padding(Theme.Space.xl)
        }
        .foregroundStyle(Theme.text)
        .onAppear {
            if reduceMotion { isClosed = true } else { withAnimation(.spring(response: 0.4, dampingFraction: 0.45).delay(0.35)) { isClosed = true } }
        }
    }

    private var isBedtime: Bool { if case .schedule(let window) = state { window.schedule.kind == .bedtime } else { false } }

    private var text: String {
        switch state {
        case .free, .limitReached: t("block.limit")
        case .paused(let until): until.map { t("block.pausedUntil", Format.time($0)) } ?? t("block.paused")
        case .schedule(let window): t(isBedtime ? "block.bedtimeUntil" : "block.scheduleUntil", Format.time(window.end))
        }
    }

    @ViewBuilder private var controls: some View {
        if askedAt != nil {
            Label(t("block.asked"), systemImage: "paperplane.fill").font(.headline).foregroundStyle(Theme.good)
        } else if isAsking {
            TextField(t("ask.reason"), text: $reason).textFieldStyle(.roundedBorder).onSubmit(send)
            Button(t("ask.send"), action: send).buttonStyle(PrimaryButton())
        } else {
            Button { withAnimation(Theme.Motion.quick) { isAsking = true } } label: { Label(t("block.ask"), systemImage: "hourglass.badge.plus") }.buttonStyle(PrimaryButton())
        }
        #if os(macOS)
        if !allowedApps.isEmpty {
            Text(t("block.allowed")).font(.subheadline).foregroundStyle(Theme.secondary)
            FlowLayout(spacing: Theme.Space.s) {
                ForEach(allowedApps, id: \.self) { id in
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                        Button(FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")) {
                            NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
                        }
                        .buttonStyle(SoftButton())
                    }
                }
            }
        }
        #endif
        Row(alignment: .top, spacing: Theme.Space.m) { CheckInButton(); SOSButton() }
        Text(t("sos.notice")).font(.footnote).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
    }

    private func send() {
        model.requestTime(group: nil, reason: reason.trimmingCharacters(in: .whitespacesAndNewlines))
        withAnimation(Theme.Motion.quick) { askedAt = Date(); isAsking = false }
    }
}

struct Padlock: View {
    let isClosed: Bool
    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width, height = proxy.size.height
            ZStack(alignment: .bottom) {
                Path { path in
                    path.move(to: CGPoint(x: width * 0.24, y: height * 0.62))
                    path.addLine(to: CGPoint(x: width * 0.24, y: height * 0.34))
                    path.addArc(center: CGPoint(x: width * 0.5, y: height * 0.34), radius: width * 0.26, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                    path.addLine(to: CGPoint(x: width * 0.76, y: height * 0.62))
                }
                .stroke(Color(hex: 0xC9B8A6), style: StrokeStyle(lineWidth: width * 0.13, lineCap: .round))
                .offset(y: isClosed ? 0 : -height * 0.17)
                RoundedRectangle(cornerRadius: width * 0.2, style: .continuous).fill(Theme.brandGradient).frame(height: height * 0.54)
                    .overlay(Circle().fill(Theme.night).frame(width: width * 0.17))
            }
        }
        .shadow(color: .black.opacity(0.2), radius: 5, y: 3)
        .accessibilityHidden(true)
    }
}

/// Explains why an app closed on a child's Mac.
struct BlockedAppNote: View {
    let app: String
    let status: GroupStatus
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @State private var asked = false

    var body: some View {
        VStack(spacing: Theme.Space.m) {
            Mascot(mood: .alert).frame(width: 110, height: 110)
            Text(t("note.title", app)).font(.display(.title2)).multilineTextAlignment(.center)
            Text(status.group.activeBlock(at: model.now).map { t("note.until", status.group.name, Format.time($0)) } ?? t(status.remaining == nil ? "note.blocked" : "note.limit", status.group.name)).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            if asked {
                Label(t("block.asked"), systemImage: "paperplane.fill").foregroundStyle(Theme.good)
            } else {
                Button(t("block.ask")) { model.requestTime(group: status.id, reason: ""); asked = true }.buttonStyle(SoftButton())
            }
            Button(t("block.close"), action: close).buttonStyle(PrimaryButton()).keyboardShortcut(.defaultAction)
        }
        .padding(Theme.Space.xl)
        .frame(width: 420, height: 380)
        .background(Backdrop())
        .foregroundStyle(Theme.text)
    }
}
