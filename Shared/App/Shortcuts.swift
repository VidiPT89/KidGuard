import AppIntents
import KidGuardCore

/// Actions for the Shortcuts app and Siri. They do what the buttons do, so the same rules apply:
/// time and pauses only from a parent's device, which has to be unlocked first.
@MainActor
enum ShortcutContext {
    static var model: AppModel {
        #if os(iOS)
        AppDelegate.model
        #else
        MacAppDelegate.makeModel()
        #endif
    }

    /// The children a parent can act on, or the reason it cannot.
    static func parentModel() throws -> AppModel {
        let model = model
        // The sample family is for looking around; Siri would only pretend to act on it.
        guard !model.isDemo else { throw ShortcutProblem.demo }
        guard model.stage == .parent else { throw ShortcutProblem.notParent }
        guard !model.children.isEmpty else { throw ShortcutProblem.noChildren }
        return model
    }
}

enum ShortcutProblem: Error, CustomLocalizedStringResourceConvertible {
    case notParent, noChildren, unknownChild, demo, notReady

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notParent: "intent.problem.parent"
        case .noChildren: "intent.problem.children"
        case .unknownChild: "intent.problem.child"
        case .demo: "intent.problem.demo"
        case .notReady: "intent.problem.ready"
        }
    }
}

struct ChildEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "intent.child"
    static let defaultQuery = ChildQuery()

    let id: String
    let name: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct ChildQuery: EntityQuery {
    @MainActor func entities(for identifiers: [String]) async throws -> [ChildEntity] {
        ShortcutContext.model.children.filter { identifiers.contains($0.id) }.map { ChildEntity(id: $0.id, name: $0.name) }
    }

    @MainActor func suggestedEntities() async throws -> [ChildEntity] {
        ShortcutContext.model.children.map { ChildEntity(id: $0.id, name: $0.name) }
    }
}

struct GiveTimeIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.give.title"
    static let description = IntentDescription("intent.give.text")
    #if os(iOS)
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    #endif

    @Parameter(title: "intent.child") var child: ChildEntity
    @Parameter(title: "intent.minutes", default: 15, inclusiveRange: (5, 120)) var minutes: Int

    static var parameterSummary: some ParameterSummary { Summary("Give \(\.$minutes) minutes to \(\.$child)") }

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try ShortcutContext.parentModel()
        guard model.family.children[child.id] != nil else { throw ShortcutProblem.unknownChild }
        let amount = min(120, max(5, minutes))
        model.give(amount, to: child.id)
        await model.flush()
        return .result(dialog: IntentDialog(stringLiteral: t("intent.give.done", amount, child.name)))
    }
}

struct PauseEveryoneIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.pause.title"
    static let description = IntentDescription("intent.pause.text")
    #if os(iOS)
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    #endif

    /// Empty means until a parent resumes.
    @Parameter(title: "intent.minutes", inclusiveRange: (5, 240)) var minutes: Int?

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try ShortcutContext.parentModel()
        let length = minutes.map { min(240, max(5, $0)) }
        model.children.forEach { model.pause($0, minutes: length) }
        await model.flush()
        return .result(dialog: IntentDialog(stringLiteral: length.map { t("intent.pause.done.for", Strings.duration($0)) } ?? t("intent.pause.done")))
    }
}

struct ResumeEveryoneIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.resume.title"
    static let description = IntentDescription("intent.resume.text")
    #if os(iOS)
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication
    #endif

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = try ShortcutContext.parentModel()
        model.children.forEach(model.resume)
        await model.flush()
        return .result(dialog: IntentDialog(stringLiteral: t("intent.resume.done")))
    }
}

/// Reading only, so it works on a child's device too, for the child's own time.
struct TimeLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "intent.left.title"
    static let description = IntentDescription("intent.left.text")

    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = ShortcutContext.model
        let shown: [ChildProfile] = switch model.stage {
        case .parent: model.children
        case .child: model.currentChild.map { [$0] } ?? []
        default: []
        }
        guard !model.isDemo else { throw ShortcutProblem.demo }
        guard !shown.isEmpty else { throw model.stage == .parent ? ShortcutProblem.noChildren : ShortcutProblem.notReady }
        let lines = shown.map { child -> String in
            let status = model.status(of: child)
            let left = status.isBlocked ? StatusLook(status).title : status.remaining.map { t("widget.left", Strings.duration($0)) } ?? t("time.noLimitToday")
            return model.stage == .child ? left : "\(child.name): \(left)"
        }
        return .result(dialog: IntentDialog(stringLiteral: lines.joined(separator: "\n")))
    }
}

struct KidGuardShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TimeLeftIntent(), phrases: ["How much time is left in \(.applicationName)", "\(.applicationName) time left"],
                    shortTitle: "intent.left.short", systemImageName: "hourglass")
        AppShortcut(intent: GiveTimeIntent(), phrases: ["Give extra time in \(.applicationName)", "Give \(\.$child) more time in \(.applicationName)"],
                    shortTitle: "intent.give.short", systemImageName: "plus.circle")
        AppShortcut(intent: PauseEveryoneIntent(), phrases: ["Pause everyone in \(.applicationName)", "\(.applicationName) pause everyone"],
                    shortTitle: "intent.pause.short", systemImageName: "pause.fill")
        AppShortcut(intent: ResumeEveryoneIntent(), phrases: ["Resume everyone in \(.applicationName)", "\(.applicationName) resume everyone"],
                    shortTitle: "intent.resume.short", systemImageName: "play.fill")
    }
}
