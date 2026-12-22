import KidGuardCore
import SwiftUI

struct ChildShell: View {
    @Environment(AppModel.self) private var model
    @State private var sheet: Sheet?

    enum Sheet: String, Identifiable { case ask, review, sharing, settings, apps, preview; var id: String { rawValue } }

    var body: some View {
        if let child = model.currentChild {
            NavigationStack {
                home(child)
                    .navigationTitle("KidGuard")
                    .inlineTitle()
                    .toolbar {
                        ToolbarItem(placement: .primaryAction) {
                            Button { sheet = .settings } label: { Label(t("nav.settings"), systemImage: "gearshape.fill") }.accessibilityIdentifier("open-settings")
                        }
                    }
            }
            .sheet(item: $sheet) { item in
                switch item {
                case .ask: AskView(child: child)
                case .review: ReviewView()
                case .sharing: SharingView()
                case .settings: NavigationStack { SettingsView().navigationTitle(t("nav.settings")).inlineTitle().closeButton() }.sheetFrame(width: 560, height: 640)
                case .apps:
                    #if os(iOS)
                    AppUseView()
                    #else
                    EmptyView()
                    #endif
                case .preview:
                    BlockScreen(state: .limitReached, isMain: true).closeOverlay().sheetFrame(width: 640, height: 640)
                }
            }
        }
    }

    private func home(_ child: ChildProfile) -> some View {
        let status = model.status(of: child)
        return Screen(width: 980) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: Theme.Space.l) {
                    VStack(spacing: Theme.Space.l) { hero(child, status); actions }.frame(minWidth: 380)
                    VStack(spacing: Theme.Space.l) { missions(child); requests(child); day(child); more }.frame(minWidth: 340)
                }
                VStack(spacing: Theme.Space.l) { hero(child, status); actions; missions(child); requests(child); day(child); more }
            }
            .animation(Theme.Motion.smooth, value: status)
        }
        .refreshable { await model.refresh() }
    }

    // MARK: Time left

    private func hero(_ child: ChildProfile, _ status: RuleStatus) -> some View {
        let look = StatusLook(status)
        let isTeen = child.style == .teen
        return VStack(spacing: Theme.Space.m) {
            Row(spacing: Theme.Space.s) {
                LandingShield(width: 26)
                Text(t(isTeen ? "child.hello.teen" : "child.hello", child.name)).font(.display(.title2, isTeen ? .bold : .heavy))
                Spacer(minLength: 0)
            }
            TimeRing(progress: status.progress, isMuted: status.allowance == nil, lineWidth: isTeen ? 14 : 20) {
                VStack(spacing: 0) {
                    if !isTeen { Mascot(mood: look.mood).frame(maxWidth: 104, maxHeight: 104) }
                    Text(status.isBlocked ? look.title : status.remaining.map(Strings.duration) ?? t("time.noLimit"))
                        .font(.display(isTeen ? .largeTitle : .title, .heavy)).monospacedDigit()
                        .contentTransition(.numericText()).multilineTextAlignment(.center).minimumScaleFactor(0.5).lineLimit(2)
                    if !status.isBlocked, status.remaining != nil { Text(t("time.leftToday")).font(.subheadline).foregroundStyle(Theme.secondary) }
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .frame(maxWidth: 270, maxHeight: 270)
            .aspectRatio(1, contentMode: .fit)
            .accessibilityElement(children: .combine)
            Text(explanation(status)).font(.callout).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
            if let next = status.next, !status.isBlocked {
                Label(t("child.next", next.schedule.title, nextTime(next.start)), systemImage: next.schedule.symbol)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.trust).multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .card(padding: Theme.Space.xl)
    }

    private func nextTime(_ date: Date) -> String {
        model.calendar.isDate(date, inSameDayAs: model.now) ? Format.time(date) : "\(Format.weekday(Weekday(date, calendar: model.calendar))), \(Format.time(date))"
    }

    private func explanation(_ status: RuleStatus) -> String {
        switch status.state {
        case .free: status.allowance == nil ? t("child.free.noLimit") : t("child.free", Strings.duration(status.used))
        case .paused(let until): until.map { t("child.pausedUntil", Format.time($0)) } ?? t("child.paused")
        case .limitReached: t("child.limit")
        case .schedule(let window): t("child.scheduleUntil", Format.time(window.end))
        }
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: Theme.Space.m) {
            Button { sheet = .ask } label: { Label(t("ask.title"), systemImage: "hourglass.badge.plus") }.buttonStyle(PrimaryButton()).accessibilityIdentifier("ask-time")
            Row(alignment: .top, spacing: Theme.Space.m) {
                CheckInButton()
                SOSButton()
            }
            Text(t("sos.notice")).font(.footnote).foregroundStyle(Theme.secondary).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            contacts
        }
    }

    /// Someone to call when the parents do not answer.
    @ViewBuilder private var contacts: some View {
        let contacts = (model.family.family.contacts ?? []).filter { $0.dialled != nil }
        if !contacts.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.s) {
                SectionTitle(t("contacts.child"))
                ForEach(contacts) { contact in
                    if let url = contact.dialled.flatMap({ URL(string: "tel:\($0)") }) {
                        Link(destination: url) {
                            Row(spacing: Theme.Space.m) {
                                SymbolTile(symbol: "phone.fill", color: Theme.good)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(contact.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.text)
                                    Text(verbatim: contact.phone).font(.footnote).foregroundStyle(Theme.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(minHeight: Theme.minimumTarget)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(t("contacts.call", contact.name))
                        .accessibilityIdentifier("call-\(contact.id)")
                    }
                }
            }
            .card()
        }
    }

    // MARK: Missions

    private func missions(_ child: ChildProfile) -> some View {
        // What can be done now comes first; a repeated mission waiting for its day goes last.
        let missions = model.family.missions(of: child.id).filter { model.family.state(of: $0) != .approved }
            .sorted { $0.isAvailable(at: model.now) && !$1.isAvailable(at: model.now) }
        let balance = model.family.balance(of: child.id)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Row {
                SectionTitle(t("nav.missions"))
                Spacer()
                Badge(text: t("mission.balance", balance), symbol: "star.circle.fill", color: Tint.amber.color).contentTransition(.numericText())
            }
            let status = model.status(of: child)
            if balance > 0, status.allowance != nil {
                // A pause or a schedule comes before the day's time, so minutes spent now would be lost.
                switch status.state {
                case .free, .limitReached:
                    Button(t("mission.use", min(balance, 15))) { model.redeem(min(balance, 15)) }.buttonStyle(SoftButton(color: Theme.good, isWide: true))
                case .paused, .schedule:
                    Text(t("mission.use.later")).font(.footnote).foregroundStyle(Theme.secondary)
                }
            }
            if missions.isEmpty {
                EmptyState(mood: .party, title: t("child.missions.empty.title"), message: t("child.missions.empty.text"))
            }
            ForEach(missions) { mission in
                let state = model.family.state(of: mission)
                Row(spacing: Theme.Space.m) {
                    SymbolTile(symbol: mission.symbol, color: Theme.brand)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mission.title).font(.subheadline.weight(.semibold))
                        Text(state == .returned ? t("child.mission.again") : t("mission.worth", mission.minutes)).font(.footnote).foregroundStyle(Theme.secondary)
                    }
                    Spacer(minLength: 0)
                    if let day = mission.availableFrom, !mission.isAvailable(at: model.now) {
                        Badge(text: Format.day(day, now: model.now), symbol: "calendar", color: Theme.secondary)
                    } else if state == .waiting {
                        Badge(text: t("child.mission.waiting"), symbol: "clock", color: Theme.trust)
                    } else {
                        Button(t("child.mission.done")) { model.report(mission) }.buttonStyle(SoftButton(color: Theme.good)).accessibilityIdentifier("done-\(mission.id)")
                    }
                }
            }
        }
        .card()
    }

    @ViewBuilder private func requests(_ child: ChildProfile) -> some View {
        let recent = model.family.requests(of: child.id).filter { model.calendar.isDate($0.createdAt, inSameDayAs: model.now) }
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionTitle(t("child.requests"))
                ForEach(recent.prefix(3)) { request in
                    let (text, symbol, color): (String, String, Color) = switch model.state(of: request) {
                    case .pending: (t("child.request.pending"), "clock", Theme.trust)
                    case .approved(let minutes): (t("request.approved", minutes), "checkmark.circle.fill", Theme.good)
                    case .declined(let message): (message.isEmpty ? t("child.request.declined") : message, "xmark.circle.fill", Theme.danger)
                    case .reviewed(let message): (message.isEmpty ? t("review.replied") : message, "text.bubble.fill", Theme.good)
                    case .expired: (t("request.expired"), "clock.badge.xmark", Theme.secondary)
                    }
                    Row {
                        Row { Label(text, systemImage: symbol).font(.subheadline).foregroundStyle(color); Spacer(); Text(Format.time(request.createdAt)).font(.footnote).foregroundStyle(Theme.secondary) }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier(model.state(of: request) == .pending ? "request-pending" : "request-answered")
                        if model.state(of: request) == .pending {
                            Button(t("common.cancel")) { withAnimation(Theme.Motion.smooth) { model.cancel(request) } }
                                .buttonStyle(SoftButton()).accessibilityLabel(t("child.request.cancel")).accessibilityIdentifier("cancel-request")
                        }
                    }
                }
            }
            .card()
        }
    }

    @ViewBuilder private func day(_ child: ChildProfile) -> some View {
        if child.rules.schedules.contains(where: \.isEnabled) {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                SectionTitle(t("day.title"))
                DayPlan(rules: child.rules)
            }
            .card()
        }
    }

    private var more: some View {
        VStack(spacing: Theme.Space.s) {
            row(t("review.title"), "text.bubble.fill", id: "ask-review") { sheet = .review }
            row(t("sharing.title"), "eye.fill", id: "what-is-shared") { sheet = .sharing }
            #if os(iOS)
            if !model.isDemo { row(t("child.use"), "chart.bar.fill", id: "app-use") { sheet = .apps } }
            #endif
            if model.isDemo { row(t("demo.blockScreen"), "lock.fill", id: "preview-block") { sheet = .preview } }
        }
        .card()
    }

    private func row(_ title: String, _ symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Row(spacing: Theme.Space.m) {
                SymbolTile(symbol: symbol, color: Theme.trust)
                Text(title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").foregroundStyle(Theme.secondary).accessibilityHidden(true)
            }
            .frame(minHeight: Theme.minimumTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

struct CheckInButton: View {
    @Environment(AppModel.self) private var model
    @State private var sent = false

    var body: some View {
        Button {
            model.checkIn()
            withAnimation(Theme.Motion.spring) { sent = true }
            Task {
                try? await Task.sleep(for: .seconds(3))
                withAnimation(Theme.Motion.smooth) { sent = false }
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: sent ? "checkmark.circle.fill" : "hand.wave.fill").font(.title2).contentTransition(.symbolEffect(.replace))
                Text(sent ? (model.canReachFamily ? t("checkin.sent") : t("checkin.queued")) : t("checkin.title")).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            }
            .foregroundStyle(Theme.good)
            .frame(maxWidth: .infinity, minHeight: 88)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(sent)
        .accessibilityIdentifier("check-in")
    }
}

/// Held for two seconds, with the wait on screen, so it never goes off by accident.
struct SOSButton: View {
    static let hold = 2.0
    @Environment(AppModel.self) private var model
    @State private var pressedAt: Date?
    @State private var sent = false
    @State private var timer: Task<Void, Never>?

    var body: some View {
        TimelineView(.animation(paused: pressedAt == nil)) { timeline in
            let elapsed = pressedAt.map { timeline.date.timeIntervalSince($0) } ?? 0
            let progress = min(1, max(0, elapsed / Self.hold))
            VStack(spacing: 6) {
                if sent {
                    Image(systemName: "checkmark.circle.fill").font(.title2)
                } else if pressedAt != nil {
                    Text(verbatim: "\(max(1, Int((Self.hold - elapsed).rounded(.up))))").font(.display(.title, .heavy)).monospacedDigit().contentTransition(.numericText())
                } else {
                    Text(verbatim: "SOS").font(.display(.title2, .black))
                }
                Text(sent ? sentText : pressedAt == nil ? t("sos.hold") : t("sos.holding")).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
            }
            .foregroundStyle(Theme.onFill)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 88)
            .background {
                GeometryReader { proxy in
                    Theme.dangerFill
                    Color.black.opacity(0.28).frame(width: proxy.size.width * progress)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .scaleEffect(pressedAt == nil ? 1 : 0.97)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            // Sliding away cancels it.
            if abs(value.translation.width) > 80 || abs(value.translation.height) > 80 { cancel() } else { begin() }
        }.onEnded { _ in cancel() })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(t("sos.label"))
        .accessibilityValue(sent ? sentText : "")
        .accessibilityHint(t("sos.hold"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { send() }
        .accessibilityIdentifier("sos")
    }

    /// Without a connection the alert waits on the device, and saying the parents know would not be true.
    private var sentText: String { model.canReachFamily ? t("sos.sent") : t("sos.queued") }

    private func begin() {
        guard pressedAt == nil, timer == nil, !sent else { return }
        withAnimation(Theme.Motion.quick) { pressedAt = Date() }
        Feedback.haptic(.lock)
        timer = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            Feedback.haptic(.lock)
            try? await Task.sleep(for: .seconds(Self.hold - 1))
            guard !Task.isCancelled else { return }
            send()
        }
    }

    private func cancel() {
        timer?.cancel()
        timer = nil
        withAnimation(Theme.Motion.quick) { pressedAt = nil }
    }

    private func send() {
        model.sendSOS()
        withAnimation(Theme.Motion.spring) { sent = true; pressedAt = nil }
        Task {
            try? await Task.sleep(for: .seconds(model.canReachFamily ? 4 : 8))
            withAnimation(Theme.Motion.smooth) { sent = false }
        }
    }
}

struct AskView: View {
    let child: ChildProfile
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var group: String?
    @State private var minutes = 15
    @State private var reason = ""

    var body: some View {
        let status = model.status(of: child)
        let blocked = status.groups.filter { $0.isBlocked || $0.remaining != nil }
        NavigationStack {
            Screen(width: 460) {
                VStack(spacing: Theme.Space.l) {
                    if child.style == .child { Mascot(mood: .happy).frame(width: 120, height: 120) }
                    Text(t("ask.text")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                    if !blocked.isEmpty {
                        let groups = blocked.map(\.group)
                        Settled(value: [group ?? ""] + groups.flatMap { [$0.id, $0.name] }) {
                            Picker(t("ask.what"), selection: $group) {
                                Text(t("request.time")).tag(String?.none)
                                ForEach(groups) { Text($0.name).tag(Optional($0.id)) }
                            }
                        }
                    }
                    VStack(alignment: .leading, spacing: Theme.Space.s) {
                        Text(t("ask.minutes")).font(.subheadline.weight(.semibold))
                        Picker(t("ask.minutes"), selection: $minutes) {
                            ForEach([15, 30, 60], id: \.self) { Text(verbatim: "\($0) min").tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .accessibilityIdentifier("ask-minutes")
                    }
                    TextField(t("ask.reason"), text: $reason, axis: .vertical)
                        .lineLimit(2...4).textFieldStyle(.plain).padding(Theme.Space.m)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.text.opacity(0.15)))
                    Button(t("ask.send")) {
                        model.requestTime(group: group, minutes: minutes, reason: String(reason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200)))
                        dismiss()
                    }
                    .buttonStyle(PrimaryButton())
                    .accessibilityIdentifier("ask-send")
                }
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(t("ask.title"))
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } } }
        }
        .sheetFrame(width: 460, height: 520)
    }
}

/// For the child to say that a rule is not working, in their own words.
struct ReviewView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""

    var body: some View {
        let text = String(reason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
        NavigationStack {
            Screen(width: 460) {
                VStack(spacing: Theme.Space.l) {
                    Text(t("review.text")).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                    TextField(t("review.placeholder"), text: $reason, axis: .vertical)
                        .lineLimit(3...6).textFieldStyle(.plain).padding(Theme.Space.m)
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.text.opacity(0.15)))
                        .accessibilityIdentifier("review-text")
                    Button(t("ask.send")) { model.requestReview(text); dismiss() }
                        .buttonStyle(PrimaryButton()).disabled(text.isEmpty).accessibilityIdentifier("review-send")
                }
                .frame(maxWidth: .infinity)
            }
            .navigationTitle(t("review.title"))
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } } }
        }
        .sheetFrame(width: 460, height: 420)
    }
}

/// Always within reach of the child: exactly what the parents can see, in plain words.
struct SharingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let last = model.session.childID.flatMap { model.lastReading(of: $0) }
        NavigationStack {
            Screen(width: 560) {
                Row(spacing: Theme.Space.m) {
                    Mascot(mood: .happy).frame(width: 90, height: 90)
                    Text(t("sharing.intro")).font(.callout)
                }
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    SectionTitle(t("sharing.yes"))
                    item("location.fill", "sharing.location", last.map { t("sharing.lastLocation", Format.ago($0.date, now: model.now)) } ?? t("sharing.noLocation"), Theme.trust)
                    item("hourglass", "sharing.time", t("sharing.time.text"), Theme.trust)
                    item("battery.75percent", "sharing.device", t("sharing.device.text"), Theme.trust)
                    item("star.fill", "sharing.missions", t("sharing.missions.text"), Theme.trust)
                }
                .card()
                VStack(alignment: .leading, spacing: Theme.Space.l) {
                    SectionTitle(t("sharing.no"))
                    ForEach(["messages", "calls", "screen", "sound", "browsing"], id: \.self) { key in
                        Label(t("sharing.never.\(key)"), systemImage: "nosign").foregroundStyle(Theme.good)
                    }
                }
                .card()
                if !adults.isEmpty { Label(t("sharing.adults", adults), systemImage: "person.2.fill").font(.footnote).foregroundStyle(Theme.secondary) }
                Text(retention).font(.footnote).foregroundStyle(Theme.secondary)
            }
            .navigationTitle(t("sharing.title"))
            .inlineTitle()
            .closeButton()
        }
        .sheetFrame(width: 540, height: 640)
    }

    private var adults: String {
        model.family.sortedGuardians.filter { model.family.trustedAdults[$0.id] != nil }.map(\.name).formatted(.list(type: .and).locale(Format.locale))
    }

    private var retention: String {
        switch model.family.family.retention {
        case .month: t("sharing.keep", 30)
        case .week: t("sharing.keep", 7)
        case .none: t("sharing.keep.none")
        }
    }

    private func item(_ symbol: String, _ title: String, _ text: String, _ color: Color) -> some View {
        Row(alignment: .top, spacing: Theme.Space.m) {
            SymbolTile(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 2) {
                Text(t(title)).font(.subheadline.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(Theme.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    func closeButton() -> some View { modifier(CloseButton()) }
    func closeOverlay() -> some View { modifier(CloseOverlay()) }
}

private struct CloseButton: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    func body(content: Content) -> some View {
        content.toolbar { ToolbarItem(placement: .confirmationAction) { Button(t("common.done")) { dismiss() }.accessibilityIdentifier("close") } }
    }
}

private struct CloseOverlay: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    func body(content: Content) -> some View {
        content.overlay(alignment: .topTrailing) {
            Button { dismiss() } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(RoundIcon()).padding().accessibilityLabel(t("common.done"))
        }
    }
}
