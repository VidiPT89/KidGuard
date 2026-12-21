import Foundation

public struct GeofenceTracker: Codable, Hashable, Sendable {
    public struct Crossing: Equatable, Sendable {
        public var placeID: String
        public var entered: Bool
    }

    /// Places the child is currently in. Nil until the first usable reading, which sets the scene without alerts.
    public private(set) var inside: Set<String>?

    public init() {}

    /// Leaving takes a margin beyond the radius, so standing at the edge does not send alert after alert.
    public static func exitMargin(for place: Place, accuracy: Double) -> Double {
        max(50, place.radius * 0.2, min(accuracy, 200))
    }

    public mutating func update(coordinate: Coordinate, accuracy: Double, places: [Place]) -> [Crossing] {
        let known = Set(places.map(\.id))
        let previous = inside?.intersection(known)
        // The scene can only be set by a reading precise enough to judge every place.
        if previous == nil, places.contains(where: { accuracy > max($0.radius, 150) }) { return [] }
        var current = previous ?? []
        var crossings: [Crossing] = []
        for place in places {
            // A reading vaguer than the place itself cannot tell in from out.
            guard accuracy <= max(place.radius, 150) else { continue }
            let distance = place.coordinate.distance(to: coordinate)
            if current.contains(place.id) {
                if distance > place.radius + Self.exitMargin(for: place, accuracy: accuracy) {
                    current.remove(place.id)
                    crossings.append(Crossing(placeID: place.id, entered: false))
                }
            } else if distance <= place.radius {
                current.insert(place.id)
                if previous != nil { crossings.append(Crossing(placeID: place.id, entered: true)) }
            }
        }
        inside = current
        return crossings
    }
}

public enum LocationHistory {
    public static func prune(_ readings: [Reading], retention: Retention, erasedAt: Date?, now: Date) -> [Reading] {
        let cutoff = max(now.addingTimeInterval(-Double(retention.days) * 86_400), erasedAt ?? .distantPast)
        let kept = readings.filter { $0.date > cutoff }
        guard retention == .none else { return kept }
        // Without history, only the latest position of each child stays, and never more than a day.
        return Dictionary(grouping: readings.filter {
            $0.date > max(now.addingTimeInterval(-86_400), erasedAt ?? .distantPast)
        }, by: \.childID).compactMap { $0.value.max { $0.date < $1.date } }
    }
}

public struct Visit: Hashable, Identifiable, Sendable {
    /// Nil while the child was between places.
    public var placeID: String?
    public var start: Date
    public var end: Date
    public var metres: Double
    public var id: Date { start }
}

public enum Route {
    /// Groups a day's readings into stays at known places and the trips between them.
    public static func visits(_ readings: [Reading], places: [Place]) -> [Visit] {
        var visits: [Visit] = []
        var last: Reading?
        for reading in readings.sorted(by: { $0.date < $1.date }) {
            let place = places
                .filter { $0.coordinate.distance(to: reading.coordinate) <= $0.radius }
                .min { $0.coordinate.distance(to: reading.coordinate) < $1.coordinate.distance(to: reading.coordinate) }
            let step = last.map { $0.coordinate.distance(to: reading.coordinate) } ?? 0
            if var current = visits.last, current.placeID == place?.id {
                current.end = reading.date
                if place == nil { current.metres += step }
                visits[visits.count - 1] = current
            } else {
                if let index = visits.indices.last, visits[index].placeID == nil {
                    visits[index].end = reading.date
                    visits[index].metres += step
                }
                visits.append(Visit(placeID: place?.id, start: place == nil ? (last?.date ?? reading.date) : reading.date,
                                    end: reading.date, metres: place == nil ? step : 0))
            }
            last = reading
        }
        return visits
    }
}
