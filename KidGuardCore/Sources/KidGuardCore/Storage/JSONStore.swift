import Foundation

/// One Codable value per file, replaced atomically so a crash never leaves half a file.
public struct JSONStore: Sendable {
    public let folder: URL
    public init(folder: URL) { self.folder = folder }

    public func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: url(name)) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    public func save<T: Encodable>(_ value: T, to name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(value)
        #if os(iOS)
        // Extensions run while the screen is locked, so the files must stay readable after the first unlock.
        try data.write(to: url(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url(name), options: .atomic)
        #endif
    }

    public func remove(_ name: String) { try? FileManager.default.removeItem(at: url(name)) }

    private func url(_ name: String) -> URL { folder.appendingPathComponent(name + ".json") }
}
