import Foundation
import KidGuardCore
#if os(macOS)
import Security
#endif

/// The folder and preferences shared by the app, its extensions and its widgets.
enum SharedContainer {
    static let groupID: String = {
        #if os(macOS)
        Bundle.main.object(forInfoDictionaryKey: "KGAppGroup") as? String ?? ""
        #else
        "group.dev.ividi.KidGuard"
        #endif
    }()

    /// Nil when the build is not signed with the App Group. The same signature carries iCloud and Family Controls,
    /// so this also tells whether the real services can be used at all.
    static let groupFolder: URL? = {
        #if os(macOS)
        // macOS hands out a path even without the entitlement, and then asks the user for permission to use it.
        guard let task = SecTaskCreateFromSelf(nil),
              let groups = SecTaskCopyValueForEntitlement(task, "com.apple.security.application-groups" as CFString, nil) as? [String],
              groups.contains(groupID) else { return nil }
        #endif
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }()

    static var isSigned: Bool { groupFolder != nil }

    static let store: JSONStore = {
        let base = groupFolder ?? URL.applicationSupportDirectory
        return JSONStore(folder: base.appendingPathComponent("KidGuard", isDirectory: true))
    }()

    static var defaults: UserDefaults {
        (isSigned ? UserDefaults(suiteName: groupID) : nil) ?? .standard
    }

    static var language: AppLanguage {
        defaults.string(forKey: "language").flatMap(AppLanguage.init) ?? .matching(Locale.preferredLanguages)
    }

    static var strings: Strings { Strings(language) }

    // MARK: Records left by the extensions for the app to send

    private static var inbox: URL { store.folder.appendingPathComponent("inbox", isDirectory: true) }

    static func leave(_ record: SyncRecord) {
        try? JSONStore(folder: inbox).save(record, to: UUID().uuidString)
    }

    static func collect() -> [SyncRecord] {
        let files = (try? FileManager.default.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            defer { try? FileManager.default.removeItem(at: file) }
            return (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(SyncRecord.self, from: $0) }
        }
    }
}
