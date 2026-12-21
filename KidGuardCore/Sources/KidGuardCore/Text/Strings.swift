import Foundation

public enum AppLanguage: String, CaseIterable, Codable, Sendable {
    case portuguese = "pt-PT", english = "en"

    public var displayName: String { self == .portuguese ? "Português (PT-PT)" : "English" }
    public var locale: Locale { Locale(identifier: self == .portuguese ? "pt_PT" : "en_GB") }

    public static func matching(_ preferred: [String]) -> AppLanguage {
        preferred.first?.lowercased().hasPrefix("pt") == true ? .portuguese : .english
    }
}

/// Looks text up in the language chosen in the app, whatever the system language is.
public struct Strings: Sendable {
    public let language: AppLanguage
    private let bundle: Bundle

    public init(_ language: AppLanguage, in main: Bundle = .main) {
        self.language = language
        bundle = main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:)) ?? main
    }

    public func callAsFunction(_ key: String, _ arguments: CVarArg...) -> String { text(key, arguments) }

    public func text(_ key: String, _ arguments: [CVarArg]) -> String {
        let format = bundle.localizedString(forKey: key, value: nil, table: nil)
        return arguments.isEmpty ? format : String(format: format, locale: language.locale, arguments: arguments)
    }

    /// "1 h 25 min", "45 min".
    public static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60, rest = minutes % 60
        if hours == 0 { return "\(rest) min" }
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}
