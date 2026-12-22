import Foundation
import KidGuardCore

/// The little the widgets need, written by the app each time something changes.
struct WidgetSnapshot: Codable, Equatable {
    struct Child: Codable, Equatable, Identifiable {
        var id: String
        var name: String
        var tint: Tint
        var remaining: Int?
        var progress: Double
        var isBlocked: Bool
    }

    static let file = "widget"
    var children: [Child]
    var updatedAt: Date
    /// Requests waiting for an answer, on a parent's device only. Nil on a child's.
    var pending: Int?
}
