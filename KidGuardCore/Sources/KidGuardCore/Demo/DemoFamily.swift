import Foundation

/// The sample family behind Demo mode. Invented people around public streets in Porto.
public enum DemoFamily {
    public static let matilde = "demo-matilde"
    public static let tomas = "demo-tomas"
    public static let tomasPhone = "demo-tomas-iphone"
    public static let tomasMac = "demo-tomas-mac"
    public static let matildeTablet = "demo-matilde-ipad"
    public static let home = "demo-home"
    public static let school = "demo-school"
    public static let pin = "1234"

    static let homePoint = Coordinate(41.15480, -8.64350)
    static let schoolPoint = Coordinate(41.16210, -8.63420)
    static let clubPoint = Coordinate(41.15010, -8.62790)

    static let morningWalk = [
        homePoint, Coordinate(41.15590, -8.64260), Coordinate(41.15710, -8.64150), Coordinate(41.15790, -8.63980),
        Coordinate(41.15900, -8.63820), Coordinate(41.16010, -8.63690), Coordinate(41.16120, -8.63540), schoolPoint
    ]
    /// Where Matilde is when the demo opens, and the way she still has to go.
    public static let walkHome = Array(morningWalk.reversed().dropFirst(2))

    /// The demo always opens at the same time of day, so there is something going on whenever it is explored.
    public static func openingMoment(_ now: Date, calendar: Calendar) -> Date {
        TimeOfDay(16, 45).date(on: now, calendar: calendar)
    }

    /// Text written by the sample family, in both languages.
    static let phrases: [(en: String, pt: String)] = [
        ("Home", "Casa"), ("School", "Escola"), ("Swimming club", "Clube de natação"),
        ("Games", "Jogos"), ("Social media", "Redes sociais"), ("Video", "Vídeo"), ("Reading and study", "Leitura e estudo"),
        ("Tidy the bedroom", "Arrumar o quarto"), ("Read for 20 minutes", "Ler 20 minutos"),
        ("Water the plants", "Regar as plantas"), ("Walk the dog", "Passear o cão"), ("Take out the recycling", "Levar a reciclagem"),
        ("I am almost at the end of the level!", "Estou quase a acabar o nível!"),
        ("Group work for History", "Trabalho de grupo de História"),
        ("Matilde's iPad", "iPad da Matilde"), ("Tomás's iPhone", "iPhone do Tomás"), ("Tomás's MacBook", "MacBook do Tomás"),
        ("Dinner without screens", "Jantar sem ecrãs"), ("Grandma Rosa", "Avó Rosa")
    ]

    public static func make(now: Date, calendar: Calendar, language: AppLanguage) -> FamilyState {
        var state = FamilyState()
        func add<T: Syncable>(_ value: T) { if let record = try? SyncRecord(value) { state.apply(record) } }
        func say(_ english: String) -> String { language == .english ? english : phrases.first { $0.en == english }?.pt ?? english }
        func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }
        func at(_ hour: Int, _ minute: Int, daysAgo: Int = 0) -> Date {
            TimeOfDay(hour, minute).date(on: calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now, calendar: calendar)
        }
        let long = ago(60 * 24 * 40)
        let week = Dictionary(uniqueKeysWithValues: Weekday.allCases.map { ($0, Weekday.schoolDays.contains($0) ? 120 : 180) })

        var settings = FamilySettings(pin: PINRecord(secret: pin, rounds: 1_000),
                                      approvedDevices: [matildeTablet, tomasPhone, tomasMac], updatedAt: long)
        settings.retention = .week
        settings.contacts = [TrustedContact(id: "demo-contact", name: say("Grandma Rosa"), phone: "000 000 000")]
        add(settings)
        add(Guardian(id: "demo-guardian", name: "Rui", updatedAt: long))
        add(FamilyTrust(accounts: ["demo-guardian": "demo"], updatedAt: long))

        add(ChildProfile(id: matilde, name: "Matilde", age: 9, style: .child, tint: .amber, rules: RuleSet(
            dailyLimits: week,
            schedules: [
                Schedule(id: "m-bed", kind: .bedtime, days: Set(Weekday.allCases), start: TimeOfDay(21, 30), end: TimeOfDay(7, 30)),
                Schedule(id: "m-school", kind: .school, days: Weekday.schoolDays, start: TimeOfDay(8, 30), end: TimeOfDay(15, 30)),
                Schedule(id: "m-dinner", kind: .custom, name: say("Dinner without screens"), days: Set(Weekday.allCases),
                         start: TimeOfDay(19, 45), end: TimeOfDay(20, 30))
            ],
            groups: [
                AppGroup(id: "m-games", name: say("Games"), symbol: "gamecontroller.fill", tint: .orange, policy: .limited(minutes: 45)),
                AppGroup(id: "m-video", name: say("Video"), symbol: "play.rectangle.fill", tint: .red, policy: .limited(minutes: 40)),
                AppGroup(id: "m-social", name: say("Social media"), symbol: "bubble.left.and.bubble.right.fill", tint: .blue, policy: .blocked),
                AppGroup(id: "m-read", name: say("Reading and study"), symbol: "book.fill", tint: .green, policy: .alwaysAllowed)
            ],
            web: WebFilter(limitsAdultContent: true, blocked: ["example.com"], allowed: ["wikipedia.org"])), updatedAt: long))

        add(ChildProfile(id: tomas, name: "Tomás", age: 14, style: .teen, tint: .blue, rules: RuleSet(
            dailyLimits: week.mapValues { $0 + 60 },
            schedules: [
                Schedule(id: "t-bed", kind: .bedtime, days: Set(Weekday.allCases), start: TimeOfDay(23, 0), end: TimeOfDay(7, 0)),
                Schedule(id: "t-study", kind: .study, days: Set(Weekday.allCases), start: TimeOfDay(16, 30), end: TimeOfDay(18, 0))
            ],
            groups: [
                AppGroup(id: "t-games", name: say("Games"), symbol: "gamecontroller.fill", tint: .orange, policy: .limited(minutes: 60),
                         macApps: ["com.apple.Chess"]),
                AppGroup(id: "t-social", name: say("Social media"), symbol: "bubble.left.and.bubble.right.fill", tint: .blue, policy: .limited(minutes: 60)),
                AppGroup(id: "t-read", name: say("Reading and study"), symbol: "book.fill", tint: .green, policy: .alwaysAllowed,
                         macApps: ["com.apple.iBooksX", "com.apple.Notes"])
            ]), updatedAt: long))

        add(Device(id: matildeTablet, childID: matilde, name: say("Matilde's iPad"), model: .iPad, battery: 0.64, rulesVersion: long, sharesLocation: true, pairedAt: long, updatedAt: ago(2)))
        add(Device(id: tomasPhone, childID: tomas, name: say("Tomás's iPhone"), model: .iPhone, battery: 0.38, rulesVersion: long, sharesLocation: true, pairedAt: long, updatedAt: ago(6)))
        add(Device(id: tomasMac, childID: tomas, name: say("Tomás's MacBook"), model: .mac, battery: 0.91, rulesVersion: long, sharesLocation: false, pairedAt: long, updatedAt: ago(1)))
        add(AppList(deviceID: tomasMac, childID: tomas, apps: [
            InstalledApp(bundleID: "com.apple.iBooksX", name: "Books"), InstalledApp(bundleID: "com.apple.Chess", name: "Chess"),
            InstalledApp(bundleID: "com.apple.Notes", name: "Notes"), InstalledApp(bundleID: "com.apple.Photos", name: "Photos"),
            InstalledApp(bundleID: "com.apple.Safari", name: "Safari")
        ], updatedAt: ago(1)))

        // Two weeks of use, so the weekly report has something to compare with.
        let matildeDays = [72, 105, 118, 96, 164, 172, 110, 121, 126, 104, 131, 178, 180, 119]
        let tomasDays = [118, 171, 155, 180, 236, 221, 162, 149, 166, 158, 173, 214, 208, 140]
        for back in 0..<14 {
            let date = calendar.date(byAdding: .day, value: -back, to: now) ?? now
            let day = DayKey(date, calendar: calendar)
            let m = matildeDays[back], t = tomasDays[back]
            add(Usage(childID: matilde, deviceID: matildeTablet, day: day, total: m,
                      byGroup: ["m-games": m * 45 / 100, "m-video": m * 30 / 100, "m-read": m * 15 / 100], updatedAt: ago(Double(back) * 1440 + 2)))
            add(Usage(childID: tomas, deviceID: tomasPhone, day: day, total: t * 6 / 10,
                      byGroup: ["t-social": t * 32 / 100, "t-games": t * 14 / 100], updatedAt: ago(Double(back) * 1440 + 6)))
            add(Usage(childID: tomas, deviceID: tomasMac, day: day, total: t * 4 / 10,
                      byGroup: ["t-read": t * 18 / 100, "t-games": t * 12 / 100], updatedAt: ago(Double(back) * 1440 + 1)))
        }

        add(Place(id: home, name: say("Home"), symbol: "house.fill", tint: .orange, coordinate: homePoint, radius: 120, updatedAt: long))
        add(Place(id: school, name: say("School"), symbol: "graduationcap.fill", tint: .blue, coordinate: schoolPoint, radius: 150, updatedAt: long))
        add(Place(id: "demo-club", name: say("Swimming club"), symbol: "figure.pool.swim", tint: .teal, coordinate: clubPoint, radius: 130, updatedAt: long))

        func reading(_ child: String, _ point: Coordinate, _ date: Date, _ accuracy: Double = 12) {
            add(Reading(id: "demo-\(child)-\(Int(date.timeIntervalSince1970))", childID: child, coordinate: point, accuracy: accuracy, date: date))
        }
        reading(matilde, homePoint, at(7, 40), 20)
        for (index, point) in morningWalk.enumerated() { reading(matilde, point, at(8, 5 + index * 2)) }
        reading(matilde, schoolPoint, at(12, 30), 25)
        reading(matilde, schoolPoint, ago(12))
        reading(matilde, morningWalk[6], ago(4))
        reading(matilde, morningWalk[5], ago(1))
        reading(tomas, homePoint, at(7, 30), 18)
        reading(tomas, schoolPoint, at(8, 20), 20)
        reading(tomas, schoolPoint, at(13, 0), 20)
        reading(tomas, clubPoint, at(14, 40), 15)
        reading(tomas, clubPoint, at(15, 30), 15)
        reading(tomas, Coordinate(41.15492, -8.64338), at(16, 10), 14)
        reading(tomas, Coordinate(41.15488, -8.64345), ago(6), 14)

        func mission(_ id: String, _ child: String, _ title: String, _ symbol: String, _ minutes: Int, created: Date,
                     done: Date? = nil, approved: Date? = nil, repeats: Set<Weekday>? = nil) {
            let first = repeats.flatMap { MissionBoard.firstDay(of: $0, from: created, calendar: calendar) }.map { max($0, created) }
            var item = Mission(id: id, childID: child, title: say(title), symbol: symbol, minutes: minutes, createdAt: created, repeats: repeats, availableFrom: first)
            if let approved { item.verdict = .approved; item.decidedAt = approved; item.updatedAt = approved }
            add(item)
            if let done { add(MissionReport(missionID: id, updatedAt: done)) }
        }
        mission("m1", matilde, "Tidy the bedroom", "bed.double.fill", 15, created: at(7, 0), done: ago(35), repeats: Set(Weekday.allCases))
        mission("m2", matilde, "Read for 20 minutes", "book.fill", 20, created: at(7, 1))
        mission("m3", matilde, "Water the plants", "leaf.fill", 10, created: at(9, 0, daysAgo: 1), done: at(18, 0, daysAgo: 1), approved: at(19, 0, daysAgo: 1))
        mission("t1", tomas, "Walk the dog", "dog.fill", 15, created: at(7, 0), repeats: Weekday.schoolDays)
        mission("t2", tomas, "Take out the recycling", "arrow.3.trianglepath", 15, created: at(9, 0, daysAgo: 1), done: at(19, 0, daysAgo: 1), approved: at(20, 0, daysAgo: 1))

        add(TimeRequest(id: "demo-request-1", childID: matilde, minutes: 15, reason: say("I am almost at the end of the level!"), createdAt: ago(3)))
        add(TimeRequest(id: "demo-request-2", childID: tomas, groupID: "t-social", minutes: 30, reason: say("Group work for History"), createdAt: ago(9)))
        add(TimeRequest(id: "demo-request-0", childID: tomas, reason: "", createdAt: at(20, 10, daysAgo: 1)))
        add(Answer(requestID: "demo-request-0", approvedMinutes: 30, updatedAt: at(20, 14, daysAgo: 1)))
        add(Grant(id: "demo-grant-0", childID: tomas, day: DayKey(at(20, 14, daysAgo: 1), calendar: calendar), minutes: 30, createdAt: at(20, 14, daysAgo: 1)))

        func event(_ id: String, _ child: String, _ topic: Event.Topic, _ subject: String, _ date: Date, _ point: Coordinate? = nil) {
            add(Event(id: id, childID: child, topic: topic, subject: subject.isEmpty ? "" : say(subject), coordinate: point, date: date))
        }
        event("e1", matilde, .left, "Home", at(8, 7), homePoint)
        event("e2", matilde, .arrived, "School", at(8, 19), schoolPoint)
        event("e3", tomas, .arrived, "School", at(8, 20), schoolPoint)
        event("e4", tomas, .arrived, "Swimming club", at(14, 40), clubPoint)
        event("e5", tomas, .checkIn, "", at(16, 11), homePoint)
        event("e6", tomas, .arrived, "Home", at(16, 10), homePoint)
        event("e7", matilde, .missionDone, "Tidy the bedroom", ago(35))
        event("e8", matilde, .left, "School", ago(5), schoolPoint)
        event("e9", tomas, .limitReached, "", at(20, 5, daysAgo: 1))
        event("e10", matilde, .groupLimitReached, "Games", at(18, 40, daysAgo: 1))
        event("e11", tomas, .protectionStopped, "Tomás's MacBook", at(17, 20, daysAgo: 2))
        return state
    }

    /// Records whose sample text changes with the interface language. Text the visitor wrote is left alone.
    public static func translated(_ state: FamilyState, to language: AppLanguage, now: Date) -> [SyncRecord] {
        func say(_ text: String) -> String {
            guard let pair = phrases.first(where: { $0.en == text || $0.pt == text }) else { return text }
            return language == .english ? pair.en : pair.pt
        }
        var records: [SyncRecord] = []
        func change<T: Syncable>(_ value: T, _ edit: (inout T) -> Void) {
            var copy = value
            edit(&copy)
            guard copy != value else { return }
            // The nudge keeps the original date on screen and still counts as newer.
            copy.updatedAt = value.updatedAt.addingTimeInterval(0.001)
            if let record = try? SyncRecord(copy) { records.append(record) }
        }
        for child in state.children.values {
            change(child) { item in
                for index in item.rules.groups.indices { item.rules.groups[index].name = say(item.rules.groups[index].name) }
                for index in item.rules.schedules.indices { item.rules.schedules[index].name = say(item.rules.schedules[index].name) }
            }
        }
        for settings in state.settings.values {
            change(settings) { item in item.contacts = item.contacts?.map { TrustedContact(id: $0.id, name: say($0.name), phone: $0.phone) } }
        }
        for place in state.places.values { change(place) { $0.name = say($0.name) } }
        for mission in state.missions.values { change(mission) { $0.title = say($0.title) } }
        for request in state.requests.values { change(request) { $0.reason = say($0.reason) } }
        for event in state.events.values { change(event) { $0.subject = say($0.subject) } }
        for device in state.devices.values { change(device) { $0.name = say($0.name) } }
        return records
    }
}
