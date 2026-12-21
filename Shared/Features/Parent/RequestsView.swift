import KidGuardCore
import SwiftUI

struct RequestsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var replying: TimeRequest?
    @State private var declining: TimeRequest?
    @State private var message = ""

    var body: some View {
        let all = model.family.requests()
        let pending = all.filter { model.state(of: $0) == .pending }
        let answered = all.filter { model.state(of: $0) != .pending }
        Screen(width: 760) {
            if pending.isEmpty { EmptyState(mood: .asleep, title: t("request.empty.title"), message: t("request.empty.text")).card() }
            ForEach(pending) { card($0).transition(.asymmetric(insertion: .opacity, removal: .move(edge: .trailing).combined(with: .opacity))) }
            if !answered.isEmpty {
                SectionTitle(t("request.history"))
                VStack(spacing: Theme.Space.m) { ForEach(answered.prefix(20)) { history($0) } }.card()
            }
        }
        .animation(Theme.Motion.smooth, value: pending)
        .alert(t("review.reply"), isPresented: Binding { replying != nil } set: { if !$0 { replying = nil } }) {
            TextField(t("request.decline.placeholder"), text: $message)
            Button(t("review.send")) {
                if let replying { model.answer(replying, minutes: nil, message: message.trimmingCharacters(in: .whitespacesAndNewlines)) }
                message = ""
            }
            Button(t("common.cancel"), role: .cancel) { message = "" }
        } message: { Text(t("review.reply.text")) }
        .alert(t("request.decline.title"), isPresented: Binding { declining != nil } set: { if !$0 { declining = nil } }) {
            TextField(t("request.decline.placeholder"), text: $message)
            Button(t("request.decline"), role: .destructive) {
                if let declining { model.answer(declining, minutes: nil, message: message.trimmingCharacters(in: .whitespacesAndNewlines)) }
                message = ""
            }
            Button(t("common.cancel"), role: .cancel) { message = "" }
        } message: { Text(t("request.decline.text")) }
    }

    private func subject(_ request: TimeRequest) -> String {
        if request.asksReview == true { return t("review.subject") }
        let subject = request.groupID.map { id in t("request.group", model.family.children[request.childID]?.rules.groups.first { $0.id == id }?.name ?? "") } ?? t("request.time")
        return request.minutes.map { "\(subject) · \(Strings.duration($0))" } ?? subject
    }

    private func card(_ request: TimeRequest) -> some View {
        let child = model.family.children[request.childID]
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            Row(spacing: Theme.Space.m) {
                Avatar(name: child?.name ?? "?", tint: child?.tint ?? .orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(child?.name ?? "").font(.display(.headline))
                    Text(subject(request)).font(.subheadline).foregroundStyle(Theme.secondary)
                }
                Spacer(minLength: 0)
                Text(Format.ago(request.createdAt, now: model.now)).font(.footnote).foregroundStyle(Theme.secondary)
            }
            .accessibilityElement(children: .combine)
            if !request.reason.isEmpty {
                Text("“\(request.reason)”").font(.callout).padding(Theme.Space.m).frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
            }
            if request.asksReview == true {
                Row(spacing: Theme.Space.s) {
                    Button { router.open(.time, child: request.childID) } label: { Label(t("review.rules"), systemImage: Destination.time.symbol) }.buttonStyle(SoftButton(isWide: true))
                    Button { replying = request } label: { Label(t("review.reply"), systemImage: "arrowshape.turn.up.left.fill") }
                        .buttonStyle(SoftButton(color: Theme.good, isWide: true)).accessibilityIdentifier("reply-\(request.id)")
                }
            } else {
            Row(spacing: Theme.Space.s) {
                ForEach([15, 30, 60], id: \.self) { minutes in
                    Button { model.answer(request, minutes: minutes) } label: { Text(verbatim: "+\(minutes) min") }
                        .buttonStyle(SoftButton(color: Theme.good, isWide: true))
                        .overlay { if minutes == request.minutes { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.good, lineWidth: 2) } }
                        .accessibilityLabel(t("request.approve", minutes))
                        .accessibilityIdentifier("approve-\(minutes)-\(request.id)")
                }
                Button { declining = request } label: { Image(systemName: "xmark") }
                    .buttonStyle(SoftButton(color: Theme.danger))
                    .accessibilityLabel(t("request.decline"))
            }
            }
        }
        .card()
    }

    private func history(_ request: TimeRequest) -> some View {
        let child = model.family.children[request.childID]
        let (text, symbol, color): (String, String, Color) = switch model.state(of: request) {
        case .approved(let minutes): (t("request.approved", minutes), "checkmark.circle.fill", Theme.good)
        case .declined(let message): (message.isEmpty ? t("request.declined") : t("request.declinedWith", message), "xmark.circle.fill", Theme.danger)
        case .reviewed(let message): (message.isEmpty ? t("review.replied") : t("review.repliedWith", message), "text.bubble.fill", Theme.good)
        case .expired, .pending: (t("request.expired"), "clock.badge.xmark", Theme.secondary)
        }
        return Row(spacing: Theme.Space.m) {
            Image(systemName: symbol).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(child?.name ?? "") · \(subject(request))").font(.subheadline.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(Theme.secondary)
            }
            Spacer(minLength: 0)
            Text(Format.ago(request.createdAt, now: model.now)).font(.footnote).foregroundStyle(Theme.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
