import KidGuardCore
import SwiftUI

// MARK: Surfaces

struct Card: ViewModifier {
    var padding = Theme.Space.l
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous).strokeBorder(Theme.text.opacity(0.06)))
            .shadow(color: Theme.Shadow.color, radius: Theme.Shadow.radius, y: Theme.Shadow.y)
    }
}

extension View {
    func card(padding: CGFloat = Theme.Space.l) -> some View { modifier(Card(padding: padding)) }

    /// Sheets on the Mac take the size of their content, so they need one.
    @ViewBuilder func sheetFrame(width: CGFloat = 480, height: CGFloat = 560) -> some View {
        #if os(macOS)
        // On a small screen the buttons at the bottom would end up out of reach.
        frame(width: width, height: min(height, max(400, (NSScreen.main?.visibleFrame.height ?? 800) - 110)))
        #else
        self
        #endif
    }

    @ViewBuilder func inlineTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

/// The background of every screen: a quiet drift of warm light.
struct Backdrop: View {
    var tint: Color = Theme.flame
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        let strength = scheme == .dark ? 0.20 : 0.16
        ZStack {
            Theme.background
            if #available(iOS 18, macOS 15, *) {
                MeshGradient(width: 3, height: 3, points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.45], drift ? [0.65, 0.32] : [0.38, 0.5], [1, 0.4],
                    [0, 1], [0.5, 1], [1, 1]
                ], colors: [
                    tint.opacity(strength), Theme.amber.opacity(strength * 0.8), .clear,
                    Theme.amber.opacity(strength * 0.4), tint.opacity(strength * 0.35), Theme.trust.opacity(strength * 0.5),
                    .clear, .clear, .clear
                ])
            } else {
                RadialGradient(colors: [tint.opacity(strength), .clear], center: drift ? .topLeading : .top, startRadius: 0, endRadius: 520)
            }
        }
        .ignoresSafeArea()
        .onAppear {
            guard !reduceMotion, !LaunchOptions.uiTesting else { return }
            // A single slow move on arrival. A loop would redraw the screen forever.
            withAnimation(.easeInOut(duration: 6)) { drift = true }
        }
        .accessibilityHidden(true)
    }
}

/// A scrolling screen with the shared background, kept to a readable width.
struct Screen<Content: View>: View {
    var width: CGFloat = 1040
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) { content }
                .frame(maxWidth: width)
                .padding(Theme.Space.l)
                .frame(maxWidth: .infinity)
        }
        .background(Backdrop())
        .foregroundStyle(Theme.text)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.display(.title3)).foregroundStyle(Theme.text).accessibilityAddTraits(.isHeader)
    }
}

/// Redraws only when `value` changes. An open menu that is redrawn stops answering taps, and new data can arrive at any moment.
struct Settled<Value: Equatable & Sendable, Content: View>: View {
    let value: Value
    @ViewBuilder let content: () -> Content
    var body: some View { Inner(value: value, content: content).equatable() }

    private struct Inner: View, Equatable {
        nonisolated let value: Value
        let content: () -> Content
        var body: some View { content() }
        nonisolated static func == (a: Inner, b: Inner) -> Bool { a.value == b.value }
    }
}

// MARK: Buttons

struct PrimaryButton: ButtonStyle {
    var isDestructive = false
    var isWide = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.display(.headline))
            .foregroundStyle(Theme.onFill)
            .padding(.horizontal, Theme.Space.l)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: 50)
            .background(isDestructive ? AnyShapeStyle(Theme.dangerFill) : AnyShapeStyle(Theme.buttonGradient),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.Motion.quick, value: configuration.isPressed)
    }
}

struct SoftButton: ButtonStyle {
    var color: Color = Theme.brand
    var isWide = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, Theme.Space.m)
            .padding(.vertical, typeSize.isAccessibilitySize ? Theme.Space.s : 0)
            .frame(maxWidth: isWide ? .infinity : nil, minHeight: Theme.minimumTarget)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Theme.Motion.quick, value: configuration.isPressed)
    }
}

// MARK: Rows

/// Side by side, or one under the other when the text is at the accessibility sizes and would not fit.
struct Row<Content: View>: View {
    var alignment: VerticalAlignment = .center
    var spacing: CGFloat?
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing)) : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
        layout { content }
    }
}

// MARK: People and time

struct Avatar: View {
    let name: String
    let tint: Tint
    var size: CGFloat = 48

    var body: some View {
        let pair = Palette.pair(for: tint)
        Text(verbatim: String(name.prefix(1)).uppercased())
            .font(.system(size: size * 0.46, weight: .heavy, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color(hex: pair.light).gradient, in: Circle())
            .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: max(1, size * 0.04)))
            .accessibilityHidden(true)
    }
}

/// The day as a ring: it fills with a spring and warms up near the limit.
struct TimeRing<Center: View>: View {
    var progress: Double
    var isMuted = false
    var lineWidth: CGFloat = 12
    @ViewBuilder var center: Center
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        ZStack {
            Circle().stroke(Theme.text.opacity(0.09), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.004, shown))
                .stroke(isMuted ? AnyShapeStyle(Theme.secondary.opacity(0.6))
                        : AnyShapeStyle(LinearGradient(colors: Theme.ringColors(progress: progress), startPoint: .top, endPoint: .bottom)),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            center.padding(lineWidth * 1.4)
        }
        .padding(lineWidth / 2)
        .onAppear { set(progress) }
        .onChange(of: progress) { _, value in set(value) }
    }

    private func set(_ value: Double) {
        if reduceMotion { shown = value } else { withAnimation(.spring(response: 0.9, dampingFraction: 0.75)) { shown = value } }
    }
}

/// Words, colours and symbols for a child's current state.
@MainActor
struct StatusLook {
    let title: String
    let symbol: String
    let color: Color
    let mood: Mascot.Mood

    init(_ status: RuleStatus) {
        switch status.state {
        case .free:
            (title, symbol, color, mood) = (t("state.free"), "checkmark.circle.fill", Theme.good, .happy)
        case .paused:
            (title, symbol, color, mood) = (t("state.paused"), "pause.circle.fill", Theme.danger, .alert)
        case .limitReached:
            (title, symbol, color, mood) = (t("state.limit"), "hourglass.bottomhalf.filled", Theme.danger, .alert)
        case .schedule(let window):
            switch window.schedule.kind {
            case .bedtime: (title, symbol, color, mood) = (t("state.bedtime"), "moon.zzz.fill", Theme.trust, .asleep)
            case .school: (title, symbol, color, mood) = (t("state.school"), "graduationcap.fill", Theme.trust, .alert)
            case .study: (title, symbol, color, mood) = (t("state.study"), "book.fill", Theme.trust, .alert)
            case .custom: (title, symbol, color, mood) = (window.schedule.title, "calendar.badge.clock", Theme.trust, .alert)
            }
        }
    }
}

extension Schedule {
    @MainActor var title: String {
        WarningText.name(of: self, Strings(Preferences.shared.language))
    }
    var symbol: String {
        switch kind {
        case .bedtime: "moon.stars.fill"
        case .school: "graduationcap.fill"
        case .study: "book.fill"
        case .custom: "calendar"
        }
    }
}

struct Badge: View {
    let text: String
    let symbol: String
    let color: Color
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .lineLimit(typeSize.isAccessibilitySize ? nil : 1)
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct SymbolTile: View {
    let symbol: String
    let color: Color
    var size: CGFloat = 40
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct EmptyState: View {
    let mood: Mascot.Mood
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: Theme.Space.s) {
            Mascot(mood: mood).frame(width: 130, height: 130)
            Text(title).font(.display(.title3)).multilineTextAlignment(.center)
            Text(message).font(.callout).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Space.l)
        .accessibilityElement(children: .combine)
    }
}

struct ChildPicker: View {
    let children: [ChildProfile]
    @Binding var selection: String?

    var body: some View {
        if children.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Space.s) {
                    ForEach(children) { child in
                        let isOn = child.id == selection
                        Button {
                            Feedback.haptic(.tap)
                            withAnimation(Theme.Motion.quick) { selection = child.id }
                        } label: {
                            HStack(spacing: Theme.Space.s) {
                                Avatar(name: child.name, tint: child.tint, size: 28)
                                Text(child.name).font(.subheadline.weight(.semibold))
                            }
                            .padding(.leading, 8).padding(.trailing, 14)
                            .frame(minHeight: Theme.minimumTarget)
                            .background(isOn ? AnyShapeStyle(Theme.surface) : AnyShapeStyle(Color.clear), in: Capsule())
                            .overlay(Capsule().strokeBorder(isOn ? child.tint.color : Theme.text.opacity(0.12), lineWidth: isOn ? 2 : 1))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                        .accessibilityIdentifier("child-\(child.id)")
                    }
                }
                .padding(2)
            }
        }
    }
}

/// Wraps its children onto new lines when they do not fit.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        return CGSize(width: rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = arrange(subviews, width: bounds.width)
        for (index, subview) in subviews.enumerated() {
            let point = rows.points[index]
            subview.place(at: CGPoint(x: bounds.minX + point.x, y: bounds.minY + point.y), proposal: rows.proposals[index])
        }
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> (points: [CGPoint], proposals: [ProposedViewSize], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = [], proposals: [ProposedViewSize] = [], x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for subview in subviews {
            var proposal = ProposedViewSize.unspecified, size = subview.sizeThatFits(.unspecified)
            // Wider than a whole line: it has to wrap inside it.
            if size.width > width {
                proposal = ProposedViewSize(width: width, height: nil)
                size = subview.sizeThatFits(proposal)
            }
            proposals.append(proposal)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (points, proposals, widest, y + line)
    }
}

struct Confetti: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    private struct Piece { let x, delay, speed, spin, sway: Double; let color: Color }
    private static let pieces: [Piece] = (0..<90).map { index in
        func random(_ salt: Double) -> Double { let v = sin(Double(index) * 12.9898 + salt * 78.233) * 43758.5453; return v - v.rounded(.down) }
        let colors = [Theme.amber, Theme.flame, Color(hex: 0x3E8FE0), Color(hex: 0x2FB488), Theme.cream]
        return Piece(x: random(1), delay: random(2) * 0.5, speed: 0.45 + random(3) * 0.5, spin: random(4) * 8 - 4, sway: random(5) * 30, color: colors[index % colors.count])
    }

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSince(start)
                    for piece in Self.pieces {
                        let local = time - piece.delay
                        guard local > 0 else { continue }
                        let y = local * piece.speed * size.height * 0.55 - 20
                        guard y < size.height + 20 else { continue }
                        var copy = context
                        copy.translateBy(x: piece.x * size.width + sin(local * 3 + piece.sway) * piece.sway, y: y)
                        copy.rotate(by: .radians(local * piece.spin))
                        copy.scaleBy(x: 1, y: abs(cos(local * 5 + piece.sway)))
                        copy.fill(Path(roundedRect: CGRect(x: -5, y: -4, width: 10, height: 8), cornerRadius: 2), with: .color(piece.color))
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

// MARK: Dates and numbers in the chosen language

@MainActor
enum Format {
    static var locale: Locale { Preferences.shared.language.locale }

    static func time(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)) }

    static func time(_ time: TimeOfDay) -> String {
        Self.time(time.date(on: Date(timeIntervalSinceReferenceDate: 0), calendar: .current))
    }

    static func day(_ date: Date, now: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) { return t("date.today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) { return t("date.yesterday") }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) { return t("date.tomorrow") }
        let text = date.formatted(Date.FormatStyle(locale: locale).weekday(.wide).day().month(.wide))
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    static func ago(_ date: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(date) / 60)
        switch minutes {
        case ..<1: return t("ago.now")
        case ..<60: return t("ago.minutes", minutes)
        case ..<1440: return t("ago.hours", minutes / 60)
        default: return t("ago.days", minutes / 1440)
        }
    }

    static func distance(_ metres: Double) -> String {
        if metres < 1000 { return "\(Int((metres / 10).rounded()) * 10) m" }
        return (metres / 1000).formatted(.number.precision(.fractionLength(1)).locale(locale)) + " km"
    }

    static func percent(_ value: Double, signed: Bool = false) -> String {
        let style = FloatingPointFormatStyle<Double>.Percent(locale: locale).precision(.fractionLength(0))
        return signed ? value.formatted(style.sign(strategy: .always(includingZero: false))) : value.formatted(style)
    }

    static func weekday(_ day: Weekday, short: Bool = false) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let names = short ? calendar.shortStandaloneWeekdaySymbols : calendar.standaloneWeekdaySymbols
        let name = names[day.rawValue - 1].replacingOccurrences(of: ".", with: "")
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    static func days(_ days: Set<Weekday>) -> String {
        if days.count == 7 { return t("days.every") }
        if days == Weekday.schoolDays { return t("days.week") }
        if days == [.saturday, .sunday] { return t("days.weekend") }
        return Weekday.mondayFirst.filter(days.contains).map { weekday($0, short: true) }.joined(separator: ", ")
    }
}

@MainActor
enum EventText {
    static func describe(_ event: Event) -> String {
        switch event.topic {
        case .limitReached: t("event.limit")
        case .groupLimitReached: t("event.groupLimit", event.subject)
        case .scheduleStarted: t("event.schedule", event.subject)
        case .arrived: t("event.arrived", event.subject)
        case .left: t("event.left", event.subject)
        case .missionDone: t("event.mission", event.subject)
        case .checkIn: event.subject.isEmpty ? t("event.checkIn") : t("event.checkInAt", event.subject)
        case .sos: event.subject.isEmpty ? t("event.sos") : t("event.sosAt", event.subject)
        case .protectionStopped: t("event.protection", event.subject)
        case .paired: t("event.paired", event.subject)
        }
    }

    static func look(_ topic: Event.Topic) -> (symbol: String, color: Color) {
        switch topic {
        case .limitReached, .groupLimitReached: ("hourglass", Theme.brand)
        case .scheduleStarted: ("calendar.badge.clock", Theme.trust)
        case .arrived: ("mappin.circle.fill", Theme.good)
        case .left: ("figure.walk", Theme.trust)
        case .missionDone: ("star.fill", Tint.amber.color)
        case .checkIn: ("hand.wave.fill", Theme.good)
        case .sos: ("sos", Theme.danger)
        case .protectionStopped: ("exclamationmark.shield.fill", Theme.danger)
        case .paired: ("link", Theme.good)
        }
    }
}

/// A delete that asks first: one stray tap should not wipe out what a parent or a child put together.
struct ConfirmedDelete<Label: View>: View {
    let question: String
    let action: () -> Void
    @ViewBuilder var label: () -> Label
    @State private var asks = false

    var body: some View {
        Button(role: .destructive) { asks = true } label: { label() }
            .confirmationDialog(question, isPresented: $asks, titleVisibility: .visible) {
                Button(t("common.delete"), role: .destructive, action: action).accessibilityIdentifier("confirm-delete")
                Button(t("common.cancel"), role: .cancel) {}
            }
    }
}

extension ConfirmedDelete where Label == Text {
    init(_ title: String, question: String, action: @escaping () -> Void) {
        self.init(question: question, action: action) { Text(title) }
    }
}
