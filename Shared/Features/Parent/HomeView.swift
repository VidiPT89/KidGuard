import KidGuardCore
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    #if os(iOS)
    /// Tabs show whenever the window is narrow, an iPad in Split View included, so these follow the width too.
    @Environment(\.horizontalSizeClass) private var width
    #endif
    @State private var isAdding = false
    @State private var pairing: ChildProfile?
    @State private var confirming: Device?
    @State private var confirmingGuardian: Guardian?
    @State private var isRefused = false
    @State private var asksForPIN = false

    var body: some View {
        Screen {
            Row(spacing: Theme.Space.m) {
                LandingShield(width: 38)
                VStack(alignment: .leading, spacing: 2) {
                    Text(greeting).font(.display(.title2, .heavy))
                    Text(summary).font(.subheadline).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
            }

            ForEach(model.unconfirmedGuardians) { guardian in
                confirmation(t("guardian.confirm.title", guardian.name), t("guardian.confirm.text")) { confirmingGuardian = guardian } decline: { model.remove(guardian) }
            }
            ForEach(model.family.unconfirmedDevices) { device in
                confirmation(t("pair.confirm.title", device.name), t("pair.confirm.text", model.family.children[device.childID]?.name ?? "")) { confirming = device } decline: { model.unpair(device) }
            }
            ForEach(problems, id: \.device.id) { item in problem(item.device, item.state) }
            if model.isBehind { update(t("update.self.title"), t("update.self.text")) }
            if !model.devicesBehind.isEmpty {
                update(t("update.others.title"), t("update.others.text", ListFormatter.localizedString(byJoining: model.devicesBehind)))
            }
            shortcuts

            if model.children.isEmpty {
                VStack(spacing: Theme.Space.l) {
                    EmptyState(mood: .happy, title: t("home.empty.title"), message: t("home.empty.text"))
                    Button(t("child.add")) { isAdding = true }.buttonStyle(PrimaryButton())
                }
                .card()
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 310), spacing: Theme.Space.l, alignment: .top)], spacing: Theme.Space.l) {
                    ForEach(model.children) { ChildCard(child: $0) { pairing = $0 } }
                }
                FlowLayout(spacing: Theme.Space.s) {
                    if model.children.count > 1 {
                        PauseButton(everyone: model.children, isPaused: model.children.allSatisfy { $0.rules.pause?.isActive(at: model.now) == true })
                    }
                    Button { isAdding = true } label: { Label(t("child.add"), systemImage: "plus") }.buttonStyle(SoftButton())
                }
            }
            #if os(iOS)
            if width == .compact { SyncFooter() }
            #endif
        }
        .refreshable { await model.refresh() }
        .toolbar {
            #if os(iOS)
            if width == .compact {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { router.open(.activity) } label: { Label(Destination.activity.title, systemImage: Destination.activity.symbol) }
                    Button { router.open(.report) } label: { Label(Destination.report.title, systemImage: Destination.report.symbol) }
                    Button { router.open(.settings) } label: { Label(Destination.settings.title, systemImage: Destination.settings.symbol) }
                        .accessibilityIdentifier("open-settings")
                }
            }
            #endif
        }
        .sheet(isPresented: $isAdding) { AddChildView { pairing = $0 } }
        .sheet(item: $pairing) { PairingView(child: $0) }
        .pinPrompt(isPresented: $asksForPIN) {
            if let confirming { model.confirm(confirming) }
            if let confirmingGuardian { isRefused = !model.confirm(confirmingGuardian) }
            confirming = nil
            confirmingGuardian = nil
        }
        .alert(t("guardian.refused.title"), isPresented: $isRefused) { Button("OK") {} } message: { Text(t("guardian.refused.text")) }
    }

    private var greeting: String {
        switch model.calendar.component(.hour, from: model.now) {
        case 5..<12: t("greeting.morning")
        case 12..<20: t("greeting.afternoon")
        default: t("greeting.evening")
        }
    }

    private var summary: String {
        let waiting = model.pendingRequests.count
        if waiting > 0 { return waiting == 1 ? t("home.summary.one") : t("home.summary.many", waiting) }
        return t("home.summary.calm")
    }

    private var problems: [(device: Device, state: ProtectionState)] {
        model.family.devices.values.filter { model.family.family.approvedDevices.contains($0.id) }
            .map { ($0, ProtectionMonitor.state(of: $0, now: model.now)) }
            .filter { $0.1 != .active && $0.1 != .resting }
            .sorted { $0.0.id < $1.0.id }
    }

    @ViewBuilder private var shortcuts: some View {
        let requests = model.pendingRequests.count, missions = model.waitingMissions.count
        if requests + missions > 0 {
            FlowLayout(spacing: Theme.Space.s) {
                if requests > 0 {
                    Button { router.open(.requests) } label: { Label(t("home.requests", requests), systemImage: Destination.requests.symbol) }
                        .buttonStyle(SoftButton()).accessibilityIdentifier("home-requests")
                }
                if missions > 0 {
                    Button { router.open(.missions, child: model.waitingMissions.first?.childID) } label: { Label(t("home.missions", missions), systemImage: Destination.missions.symbol) }
                        .buttonStyle(SoftButton(color: Tint.amber.color))
                }
            }
        }
    }

    private func confirmation(_ title: String, _ text: String, accept: @escaping () -> Void, decline: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: Theme.Space.m) {
            Label(title, systemImage: "link.badge.plus").font(.display(.headline))
            Text(text).foregroundStyle(Theme.secondary)
            Row {
                Button(t("pair.confirm.yes")) { confirming = nil; confirmingGuardian = nil; accept(); asksForPIN = true }.buttonStyle(PrimaryButton())
                Button(t("pair.confirm.no"), action: decline).buttonStyle(SoftButton(color: Theme.danger))
            }
        }
        .card()
    }

    private func update(_ title: String, _ text: String) -> some View {
        Row(alignment: .top, spacing: Theme.Space.m) {
            SymbolTile(symbol: "arrow.down.app.fill", color: Theme.trust)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func problem(_ device: Device, _ state: ProtectionState) -> some View {
        Row(alignment: .top, spacing: Theme.Space.m) {
            SymbolTile(symbol: "exclamationmark.shield.fill", color: Theme.danger)
            VStack(alignment: .leading, spacing: 3) {
                Text(device.name).font(.headline)
                Text(state == .interrupted ? t("protection.interrupted", Format.ago(device.updatedAt, now: model.now))
                     : state == .adminAccount ? t("protection.admin") : t("protection.permission"))
                    .font(.subheadline).foregroundStyle(Theme.secondary)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

struct ChildCard: View {
    let child: ChildProfile
    let pair: (ChildProfile) -> Void
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    var body: some View {
        let status = model.status(of: child)
        let look = StatusLook(status)
        let devices = model.family.devices(of: child.id)
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            Row(spacing: Theme.Space.m) {
                Avatar(name: child.name, tint: child.tint)
                VStack(alignment: .leading, spacing: 4) {
                    Text(child.name).font(.display(.title3))
                    Badge(text: look.title, symbol: look.symbol, color: look.color)
                }
                Spacer(minLength: 0)
                TimeRing(progress: status.progress, isMuted: status.allowance == nil, lineWidth: 9) {
                    VStack(spacing: 0) {
                        Text(status.remaining.map(Strings.duration) ?? "∞")
                            .font(.display(.subheadline, .heavy)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
                            .contentTransition(.numericText())
                        Text(status.remaining == nil ? t("time.noLimit") : t("time.left")).font(.caption2).foregroundStyle(Theme.secondary).minimumScaleFactor(0.6).lineLimit(1)
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(width: 92, height: 92)
            }
            .contentShape(Rectangle())
            .onTapGesture { router.open(.time, child: child.id) }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { router.open(.time, child: child.id) }

            VStack(alignment: .leading, spacing: Theme.Space.s) {
                if devices.isEmpty {
                    Button { pair(child) } label: { Label(t("pair.device"), systemImage: "qrcode") }.buttonStyle(SoftButton(isWide: true))
                }
                ForEach(devices) { device in
                    Row(spacing: Theme.Space.s) {
                        Image(systemName: device.symbol).frame(width: 22).foregroundStyle(Theme.secondary)
                        Text(device.name)
                        Spacer(minLength: Theme.Space.s)
                        if let battery = device.battery {
                            Label(Format.percent(battery), systemImage: battery < 0.2 ? "battery.25percent" : battery < 0.6 ? "battery.50percent" : "battery.100percent")
                                .foregroundStyle(battery < 0.2 ? Theme.danger : Theme.secondary).monospacedDigit()
                        }
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
                WaitingNote(child: child)
                if let reading = model.lastReading(of: child.id) {
                    Row(spacing: Theme.Space.s) {
                        Image(systemName: "location.fill").frame(width: 22).foregroundStyle(Theme.secondary)
                        Text(model.place(at: reading.coordinate)?.name ?? t("map.onTheMove"))
                        Spacer(minLength: Theme.Space.s)
                        Text(Format.ago(reading.date, now: model.now)).foregroundStyle(Theme.secondary)
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .combine)
                }
            }

            Row(spacing: Theme.Space.s) {
                PauseButton(child: child, isPaused: isPaused(status))
                Button { Feedback.play(.success); model.give(15, to: child.id) } label: { Text(verbatim: "+15 min").frame(maxWidth: .infinity) }
                    .buttonStyle(SoftButton(color: Theme.good, isWide: true))
                    .accessibilityLabel(t("time.give", 15))
                    .accessibilityIdentifier("give-\(child.id)")
                Button { router.open(.map, child: child.id) } label: { Label(t("nav.map"), systemImage: "map.fill") }
                    .buttonStyle(SoftButton(color: Theme.trust, isWide: true))
            }
        }
        .card()
        .animation(Theme.Motion.smooth, value: status)
        .contextMenu { Button { pair(child) } label: { Label(t("pair.another"), systemImage: "qrcode") } }
    }

    private func isPaused(_ status: RuleStatus) -> Bool { if case .paused = status.state { true } else { false } }
}

/// Says that a change is still on its way, instead of pretending that it is already in force.
struct WaitingNote: View {
    let child: ChildProfile
    @Environment(AppModel.self) private var model

    var body: some View {
        let waiting = model.devicesWaiting(for: child)
        if !waiting.isEmpty {
            Label(t("rules.waiting", waiting.map(\.name).formatted(.list(type: .and).locale(Format.locale))), systemImage: "arrow.triangle.2.circlepath")
                .font(.footnote.weight(.semibold)).foregroundStyle(Theme.trust)
                .accessibilityIdentifier("rules-waiting-\(child.id)")
        }
    }
}

struct PauseButton: View {
    let children: [ChildProfile]
    let isPaused: Bool
    /// One child's card, or the whole family at dinner or family time.
    var isEveryone = false
    var id: String
    @Environment(AppModel.self) private var model

    init(child: ChildProfile, isPaused: Bool) {
        children = [child]
        self.isPaused = isPaused
        id = child.id
    }

    init(everyone: [ChildProfile], isPaused: Bool) {
        children = everyone
        self.isPaused = isPaused
        isEveryone = true
        id = "everyone"
    }

    var body: some View {
        if isPaused {
            Button { children.forEach(model.resume) } label: { Label(t(isEveryone ? "pause.resumeAll" : "pause.resume"), systemImage: "play.fill") }
                .buttonStyle(SoftButton(color: Theme.good, isWide: !isEveryone))
                .accessibilityIdentifier("resume-\(id)")
        } else {
            Menu {
                Button(t("pause.30")) { pause(30) }
                Button(t("pause.60")) { pause(60) }
                Button(t("pause.120")) { pause(120) }
                Button(t("pause.until")) { pause(nil) }
            } label: {
                Label(t(isEveryone ? "pause.all" : "pause.now"), systemImage: "pause.fill")
            }
            #if os(macOS)
            .menuStyle(.button)
            #endif
            .buttonStyle(SoftButton(color: Theme.danger, isWide: !isEveryone))
            .menuIndicator(.hidden)
            .accessibilityIdentifier("pause-\(id)")
        }
    }

    private func pause(_ minutes: Int?) { children.forEach { model.pause($0, minutes: minutes) } }
}

extension Device {
    var symbol: String {
        switch model { case .iPhone: "iphone"; case .iPad: "ipad"; case .mac: "laptopcomputer" }
    }
}
