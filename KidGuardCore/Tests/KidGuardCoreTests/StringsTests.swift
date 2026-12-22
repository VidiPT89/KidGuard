import Foundation
import Testing

@Suite struct StringsTests {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func catalogue(_ path: String) throws -> [String: [String: String]] {
        struct Catalogue: Decodable {
            struct Entry: Decodable { var localizations: [String: Localization]? }
            struct Localization: Decodable { var stringUnit: Unit? }
            struct Unit: Decodable { var value: String }
            var strings: [String: Entry]
        }
        let data = try Data(contentsOf: root.appendingPathComponent(path))
        return try JSONDecoder().decode(Catalogue.self, from: data).strings.mapValues { ($0.localizations ?? [:]).compactMapValues { $0.stringUnit?.value } }
    }

    static func matches(_ pattern: String, in text: String) -> [String] {
        let regex = try! NSRegularExpression(pattern: pattern)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { String(text[Range($0.range(at: $0.numberOfRanges - 1), in: text)!]) }
    }

    static let sources: String = {
        ["Shared", "KidGuard", "KidGuardMac", "Extensions", "Widgets"].flatMap { folder -> [String] in
            let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil)
            return (files?.allObjects as? [URL] ?? []).filter { $0.pathExtension == "swift" }.compactMap { try? String(contentsOf: $0, encoding: .utf8) }
        }.joined(separator: "\n")
    }()

    @Test(arguments: ["Shared/Resources/Localizable.xcstrings", "KidGuard/InfoPlist.xcstrings", "KidGuardMac/InfoPlist.xcstrings"])
    func bothLanguagesAreComplete(_ path: String) throws {
        let all = try Self.catalogue(path)
        #expect(!all.isEmpty)
        for (key, values) in all {
            #expect(Set(values.keys) == ["en", "pt-PT", "pt-BR"], "\(key)")
            // Siri needs a pt-BR folder; it carries the European text so nothing falls back to English.
            #expect(values["pt-BR"] == values["pt-PT"], "\(key)")
            for value in values.values { #expect(!value.trimmingCharacters(in: .whitespaces).isEmpty, "\(key) is empty") }
            let formats = values.mapValues { Self.matches("(%[0-9$]*[@d])", in: $0) }
            #expect(formats["en"] == formats["pt-PT"], "\(key) takes different arguments in each language")
        }
    }

    @Test func everyKeyInTheCodeExistsAndEveryStringIsUsed() throws {
        let all = Set(try Self.catalogue("Shared/Resources/Localizable.xcstrings").keys)
        for key in Self.matches("(?:\\bt|strings)\\(\"([a-zA-Z0-9.]+)\"", in: Self.sources) { #expect(all.contains(key), "\(key) has no text") }
        // Keys put together at run time, such as "nav.\(rawValue)".
        let prefixes = Self.matches("\"([a-zA-Z.]+\\.)\\\\\\(", in: Self.sources)
        let literals = Set(Self.matches("\"([a-zA-Z0-9]+(?:\\.[a-zA-Z0-9]+)+)\"", in: Self.sources))
        // Shortcuts summaries are keyed by their English text, with ${parameter} in place of each value.
        let summaries = Set(Self.matches("Summary\\(\"([^\"]+)\"\\)", in: Self.sources).map { $0.replacingOccurrences(of: #"\\\(\\\.\$(\w+)\)"#, with: "${$1}", options: .regularExpression) })
        for key in all { #expect(literals.contains(key) || summaries.contains(key) || prefixes.contains { key.hasPrefix($0) }, "\(key) is never shown") }
    }

    @Test func portugueseIsEuropean() throws {
        let brazilian = ["tela", "telas", "configurações", "celular", "senha", "usuário", "usuários", "aplicativo", "aplicativos", "arquivo", "arquivos",
                         "compartilhar", "compartilhado", "carregando", "você", "vocês", "atualizando", "deletar", "salvar", "baixar", "esporte", "time", "registro", "contato"]
        for (key, values) in try Self.catalogue("Shared/Resources/Localizable.xcstrings") {
            let words = Set((values["pt-PT"] ?? "").lowercased().split { !$0.isLetter }.map(String.init))
            #expect(words.isDisjoint(with: brazilian), "\(key)")
        }
    }
}
