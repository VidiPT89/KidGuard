import KidGuardCore
import SwiftUI

enum Appearance: String, CaseIterable {
    case dark, light, system
    var scheme: ColorScheme? { switch self { case .dark: .dark; case .light: .light; case .system: nil } }
}

enum AlertTopic: String, CaseIterable {
    case requests, places, missions, limits, protection
}

@MainActor @Observable
final class Preferences {
    static let shared = Preferences()

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private(set) var strings: Strings

    var language: AppLanguage {
        didSet {
            strings = Strings(language)
            defaults.set(language.rawValue, forKey: "language")
        }
    }
    var appearance: Appearance { didSet { defaults.set(appearance.rawValue, forKey: "appearance") } }
    var sounds: Bool { didSet { defaults.set(sounds, forKey: "sounds") } }
    var haptics: Bool { didSet { defaults.set(haptics, forKey: "haptics") } }
    var biometrics: Bool { didSet { defaults.set(biometrics, forKey: "biometrics") } }
    var mutedTopics: Set<String> { didSet { defaults.set(Array(mutedTopics), forKey: "mutedTopics") } }

    private init() {
        if LaunchOptions.uiTesting {
            let name = "KidGuard.uiTesting"
            UserDefaults().removePersistentDomain(forName: name)
            defaults = UserDefaults(suiteName: name) ?? .standard
        } else {
            defaults = SharedContainer.defaults
        }
        let language = LaunchOptions.value("-language").flatMap(AppLanguage.init)
            ?? (LaunchOptions.uiTesting ? .english : defaults.string(forKey: "language").flatMap(AppLanguage.init) ?? .matching(Locale.preferredLanguages))
        self.language = language
        strings = Strings(language)
        appearance = (LaunchOptions.value("-appearance") ?? defaults.string(forKey: "appearance")).flatMap(Appearance.init) ?? .system
        sounds = defaults.object(forKey: "sounds") as? Bool ?? true
        haptics = defaults.object(forKey: "haptics") as? Bool ?? true
        biometrics = defaults.bool(forKey: "biometrics")
        mutedTopics = Set(defaults.stringArray(forKey: "mutedTopics") ?? [])
    }

    func allows(_ topic: AlertTopic) -> Bool { !mutedTopics.contains(topic.rawValue) }
    func set(_ topic: AlertTopic, _ isOn: Bool) {
        if isOn { mutedTopics.remove(topic.rawValue) } else { mutedTopics.insert(topic.rawValue) }
    }
}

enum LaunchOptions {
    static let arguments = ProcessInfo.processInfo.arguments
    static let uiTesting = arguments.contains("-uiTesting")
    static let demo = arguments.contains("-demo")
    static func value(_ name: String) -> String? {
        guard let index = arguments.firstIndex(of: name), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }
}

/// Text in the chosen language. Views that call it update as soon as the language changes.
@MainActor func t(_ key: String, _ arguments: CVarArg...) -> String {
    _ = Preferences.shared.language
    return Preferences.shared.strings.text(key, arguments)
}
