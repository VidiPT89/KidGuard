import Foundation

public enum Role: String, Codable, Sendable { case parent, child }

/// Everything the family shares is one of these. Each kind has a single side that writes it,
/// so the two sides never edit the same record.
public enum RecordKind: String, Codable, CaseIterable, Sendable {
    case child, place, mission, grant, answer, locationAsk, familySettings, trust
    case device, appList, usage, missionReport, redemption, request, reading, event
    /// An adult asking to join. Anyone invited may write one; it means nothing until the owner trusts it.
    case guardian

    public var owner: Role {
        switch self {
        case .child, .place, .mission, .grant, .answer, .locationAsk, .familySettings, .trust: .parent
        case .device, .appList, .usage, .missionReport, .redemption, .request, .reading, .event, .guardian: .child
        }
    }
}

public protocol Syncable: Codable, Identifiable, Hashable, Sendable where ID == String {
    static var kind: RecordKind { get }
    var updatedAt: Date { get set }
}

// MARK: Written by the parent

public struct ChildProfile: Syncable {
    public static let kind = RecordKind.child
    public enum Style: String, Codable, CaseIterable, Sendable { case child, teen }

    public var id: String
    public var name: String
    public var age: Int
    public var style: Style
    public var tint: Tint
    public var rules: RuleSet
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, name: String, age: Int, style: Style, tint: Tint,
                rules: RuleSet = RuleSet(), updatedAt: Date) {
        self.id = id; self.name = name; self.age = age; self.style = style; self.tint = tint
        self.rules = rules; self.updatedAt = updatedAt
    }
}

public struct Coordinate: Codable, Hashable, Sendable {
    public var latitude: Double, longitude: Double
    public init(_ latitude: Double, _ longitude: Double) { self.latitude = latitude; self.longitude = longitude }

    /// Great-circle distance in metres.
    public func distance(to other: Coordinate) -> Double {
        let radians = Double.pi / 180
        let dLat = (other.latitude - latitude) * radians, dLon = (other.longitude - longitude) * radians
        let a = pow(sin(dLat / 2), 2) + cos(latitude * radians) * cos(other.latitude * radians) * pow(sin(dLon / 2), 2)
        return 2 * 6_371_000 * asin(min(1, sqrt(a)))
    }
}

public struct Place: Syncable {
    public static let kind = RecordKind.place
    public static let radiusRange: ClosedRange<Double> = 100...1000

    public var id: String
    public var name: String
    public var symbol: String
    public var tint: Tint
    public var coordinate: Coordinate
    public var radius: Double
    public var notifiesArrival: Bool
    public var notifiesDeparture: Bool
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, name: String, symbol: String = "house.fill", tint: Tint = .orange,
                coordinate: Coordinate, radius: Double = 150, notifiesArrival: Bool = true,
                notifiesDeparture: Bool = true, updatedAt: Date) {
        self.id = id; self.name = name; self.symbol = symbol; self.tint = tint; self.coordinate = coordinate
        self.radius = radius; self.notifiesArrival = notifiesArrival
        self.notifiesDeparture = notifiesDeparture; self.updatedAt = updatedAt
    }
}

public struct Mission: Syncable {
    public static let kind = RecordKind.mission
    public enum Verdict: String, Codable, Sendable { case approved, returned }

    public var id: String
    public var childID: String
    public var title: String
    public var symbol: String
    public var minutes: Int
    public var createdAt: Date
    public var verdict: Verdict?
    public var decidedAt: Date?
    public var updatedAt: Date
    /// The days a repeating mission comes back on. Nil or empty: done once.
    public var repeats: Set<Weekday>?
    /// A repeated mission waits for its day before it can be done.
    public var availableFrom: Date?
    /// The first mission of a repeating series, shared by every copy.
    public var seriesID: String?

    public init(id: String = UUID().uuidString, childID: String, title: String, symbol: String, minutes: Int, createdAt: Date,
                repeats: Set<Weekday>? = nil, availableFrom: Date? = nil, seriesID: String? = nil) {
        self.id = id; self.childID = childID; self.title = title; self.symbol = symbol
        self.minutes = minutes; self.createdAt = createdAt; self.updatedAt = createdAt
        self.repeats = repeats?.isEmpty == true ? nil : repeats
        self.availableFrom = availableFrom; self.seriesID = seriesID
    }

    public func isAvailable(at now: Date) -> Bool { availableFrom.map { now >= $0 } ?? true }
}

/// Extra minutes given for one day, for everything or for a single group.
public struct Grant: Syncable {
    public static let kind = RecordKind.grant

    public var id: String
    public var childID: String
    public var day: DayKey
    public var minutes: Int
    public var groupID: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, childID: String, day: DayKey, minutes: Int, groupID: String? = nil, createdAt: Date) {
        self.id = id; self.childID = childID; self.day = day; self.minutes = minutes
        self.groupID = groupID; self.createdAt = createdAt; self.updatedAt = createdAt
    }

    /// While a grant is running it also lifts a schedule or a blocked group.
    public func isRunning(at now: Date) -> Bool { now >= createdAt && now < createdAt.addingTimeInterval(Double(minutes) * 60) }
}

/// The reply to a request. It shares the request's identifier, so a request has one answer at most.
public struct Answer: Syncable {
    public static let kind = RecordKind.answer
    public var id: String
    public var approvedMinutes: Int?
    public var message: String
    public var updatedAt: Date

    public init(requestID: String, approvedMinutes: Int?, message: String = "", updatedAt: Date) {
        id = requestID; self.approvedMinutes = approvedMinutes; self.message = message; self.updatedAt = updatedAt
    }
}

/// A parent asking for a fresh position. One per child, identified by the child.
public struct LocationAsk: Syncable {
    public static let kind = RecordKind.locationAsk
    public var id: String
    public var updatedAt: Date
    public init(childID: String, updatedAt: Date) { id = childID; self.updatedAt = updatedAt }
}

public enum Retention: String, Codable, CaseIterable, Sendable {
    case month, week, none
    public var days: Int { switch self { case .month: 30; case .week: 7; case .none: 0 } }
}

public struct TrustedContact: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var phone: String

    public init(id: String = UUID().uuidString, name: String, phone: String) { self.id = id; self.name = name; self.phone = phone }

    /// Only what a phone can dial, or nil when it is not a number.
    public var dialled: String? {
        let digits = phone.filter { $0.isASCII && $0.isNumber }
        guard (3...15).contains(digits.count) else { return nil }
        return (phone.trimmingCharacters(in: .whitespaces).hasPrefix("+") ? "+" : "") + digits
    }
}

/// Another adult who looks after the children with their own iCloud account.
/// How the family's data is written. It goes up when a version of the app stores something an older one
/// would drop when it saves, such as changes for a single day or repeating missions.
public enum DataFormat {
    public static let current = 2
}

public struct Guardian: Syncable {
    public static let kind = RecordKind.guardian
    public var id: String
    public var name: String
    public var updatedAt: Date
    /// The data format of the app on this adult's device. Nil: older than format 2.
    public var format: Int?
    public init(id: String, name: String, updatedAt: Date, format: Int? = DataFormat.current) {
        self.id = id; self.name = name; self.updatedAt = updatedAt; self.format = format
    }
}

/// Which accounts may write rules besides the owner's. Only the owner's own copy of this counts.
public struct FamilyTrust: Syncable {
    public static let kind = RecordKind.trust
    public static let sharedID = "trust"
    public var id = Self.sharedID
    /// iCloud account by guardian.
    public var accounts: [String: String]
    public var updatedAt: Date
    public init(accounts: [String: String] = [:], updatedAt: Date) { self.accounts = accounts; self.updatedAt = updatedAt }
}

public struct FamilySettings: Syncable {
    public static let kind = RecordKind.familySettings
    public static let sharedID = "family"
    public var id = Self.sharedID
    public var pin: PINRecord?
    public var retention: Retention
    /// Location history recorded before this moment is erased on every device.
    public var historyErasedAt: Date?
    /// Devices a parent has confirmed. Data from any other device is ignored.
    public var approvedDevices: Set<String>
    /// Digest of the pairing code currently on the parent's screen.
    public var pairingCode: PINRecord?
    /// People the child can call for help.
    public var contacts: [TrustedContact]?
    public var updatedAt: Date

    public init(pin: PINRecord? = nil, retention: Retention = .week, approvedDevices: Set<String> = [], updatedAt: Date) {
        self.pin = pin; self.retention = retention; self.approvedDevices = approvedDevices; self.updatedAt = updatedAt
    }
}

// MARK: Written by the child's device

public struct Device: Syncable {
    public static let kind = RecordKind.device
    public enum Model: String, Codable, Sendable { case iPhone, iPad, mac }
    public enum Protection: String, Codable, Sendable {
        case active, needsPermission, adminAccount
        /// Asleep, logged out or shut down on purpose: silence is expected.
        case resting
    }

    public var id: String
    public var childID: String
    public var name: String
    public var model: Model
    /// 0 to 1, or nil when the device has no battery to report.
    public var battery: Double?
    public var protection: Protection
    /// The version of the child's rules this device is applying, so parents know that a change arrived.
    public var rulesVersion: Date?
    /// Whether this device may share its location. Nil when it has not said yet.
    public var sharesLocation: Bool?
    /// The data format of the app on this device. Nil: older than format 2.
    public var format: Int?
    public var pairedAt: Date
    public var updatedAt: Date

    public init(id: String, childID: String, name: String, model: Model, battery: Double? = nil,
                protection: Protection = .active, rulesVersion: Date? = nil, sharesLocation: Bool? = nil, pairedAt: Date, updatedAt: Date) {
        self.id = id; self.childID = childID; self.name = name; self.model = model; self.battery = battery
        self.protection = protection; self.rulesVersion = rulesVersion; self.sharesLocation = sharesLocation
        self.pairedAt = pairedAt; self.updatedAt = updatedAt
    }

    public func applies(_ child: ChildProfile) -> Bool { rulesVersion.map { $0.timeIntervalSince(child.updatedAt) > -1 } ?? false }
}

/// The apps installed on a Mac. Kept apart from `Device`, which changes every few minutes.
public struct AppList: Syncable {
    public static let kind = RecordKind.appList
    /// The device's identifier.
    public var id: String
    public var childID: String
    public var apps: [InstalledApp]
    public var updatedAt: Date

    public init(deviceID: String, childID: String, apps: [InstalledApp], updatedAt: Date) {
        id = deviceID; self.childID = childID; self.apps = apps; self.updatedAt = updatedAt
    }
}

/// Minutes used on one device in one day.
public struct Usage: Syncable {
    public static let kind = RecordKind.usage
    public var id: String
    public var childID: String
    public var deviceID: String
    public var day: DayKey
    public var total: Int
    public var byGroup: [String: Int]
    public var updatedAt: Date

    public init(childID: String, deviceID: String, day: DayKey, total: Int = 0, byGroup: [String: Int] = [:], updatedAt: Date) {
        id = "\(deviceID)-\(day)"
        self.childID = childID; self.deviceID = deviceID; self.day = day; self.total = total
        self.byGroup = byGroup; self.updatedAt = updatedAt
    }
}

/// The child saying a mission is done. It shares the mission's identifier.
public struct MissionReport: Syncable {
    public static let kind = RecordKind.missionReport
    public var id: String
    public var updatedAt: Date
    public init(missionID: String, updatedAt: Date) { id = missionID; self.updatedAt = updatedAt }
}

/// The child turning earned minutes into screen time for today.
public struct Redemption: Syncable {
    public static let kind = RecordKind.redemption
    public var id: String
    public var childID: String
    public var day: DayKey
    public var minutes: Int
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, childID: String, day: DayKey, minutes: Int, updatedAt: Date) {
        self.id = id; self.childID = childID; self.day = day; self.minutes = minutes; self.updatedAt = updatedAt
    }
}

public struct TimeRequest: Syncable {
    public static let kind = RecordKind.request
    public var id: String
    public var childID: String
    /// Nil asks for more time in general; otherwise asks to open one group.
    public var groupID: String?
    /// How much the child would like, when they said.
    public var minutes: Int?
    /// True when the child wants to talk about a rule instead of asking for time.
    public var asksReview: Bool?
    public var reason: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: String = UUID().uuidString, childID: String, groupID: String? = nil, minutes: Int? = nil, asksReview: Bool? = nil, reason: String = "", createdAt: Date) {
        self.id = id; self.childID = childID; self.groupID = groupID; self.minutes = minutes; self.asksReview = asksReview; self.reason = reason
        self.createdAt = createdAt; self.updatedAt = createdAt
    }
}

public struct Reading: Syncable {
    public static let kind = RecordKind.reading
    public var id: String
    public var childID: String
    public var coordinate: Coordinate
    /// Radius of uncertainty in metres.
    public var accuracy: Double
    public var updatedAt: Date
    public var date: Date { updatedAt }

    public init(id: String = UUID().uuidString, childID: String, coordinate: Coordinate, accuracy: Double, date: Date) {
        self.id = id; self.childID = childID; self.coordinate = coordinate; self.accuracy = accuracy; updatedAt = date
    }
}

public struct Event: Syncable {
    public static let kind = RecordKind.event
    public enum Topic: String, Codable, CaseIterable, Sendable {
        case limitReached, groupLimitReached, scheduleStarted, arrived, left, missionDone, checkIn, sos, protectionStopped, paired
    }

    public var id: String
    public var childID: String
    public var topic: Topic
    /// A name written by the family: a place, a group or a mission.
    public var subject: String
    public var coordinate: Coordinate?
    public var updatedAt: Date
    public var date: Date { updatedAt }

    public init(id: String = UUID().uuidString, childID: String, topic: Topic, subject: String = "", coordinate: Coordinate? = nil, date: Date) {
        self.id = id; self.childID = childID; self.topic = topic; self.subject = subject
        self.coordinate = coordinate; updatedAt = date
    }
}
