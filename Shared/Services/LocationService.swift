import CoreLocation
import KidGuardCore

/// Follows the child's device with as little battery as possible. Precise readings only happen when asked for.
@MainActor
final class LocationService: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var monitor: CLMonitor?
    private var monitorTask: Task<Void, Never>?
    /// Changes to the places, one after the other, so they never race each other.
    private var placesTask: Task<Void, Never>?
    private var watched: [Place] = []
    private var isRunning = false

    var onReading: ((Coordinate, Double, Date) -> Void)?
    var onAuthorizationChange: (() -> Void)?

    override init() {
        super.init()
        manager.delegate = self
    }

    var authorization: CLAuthorizationStatus { manager.authorizationStatus }
    var isAuthorized: Bool {
        #if os(macOS)
        authorization == .authorizedAlways
        #else
        authorization == .authorizedAlways || authorization == .authorizedWhenInUse
        #endif
    }

    /// Nil until the person has answered.
    var isSharing: Bool? { authorization == .notDetermined ? nil : isAuthorized }

    /// iOS only offers "Always" after "While Using", so this may take two rounds.
    func requestAuthorization() {
        #if os(iOS)
        if authorization == .notDetermined { manager.requestWhenInUseAuthorization() } else { manager.requestAlwaysAuthorization() }
        #else
        manager.requestAlwaysAuthorization()
        manager.startUpdatingLocation()
        #endif
    }

    func start(places: [Place]) {
        guard isAuthorized else { return }
        if !isRunning {
            isRunning = true
            #if os(iOS)
            // The system's own indicator stays on, on purpose: sharing is never hidden from the child.
            manager.showsBackgroundLocationIndicator = true
            manager.allowsBackgroundLocationUpdates = true
            manager.startMonitoringVisits()
            #endif
            manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            manager.startMonitoringSignificantLocationChanges()
            manager.requestLocation()
        }
        if places != watched { watch(places) }
    }

    func stop() {
        isRunning = false
        #if os(iOS)
        manager.stopMonitoringVisits()
        #endif
        manager.stopMonitoringSignificantLocationChanges()
        manager.stopUpdatingLocation()
        // The monitor itself stays for the life of the app, with no places left in it.
        watch([])
    }

    /// One precise reading, for a parent's request, a check-in or an SOS.
    func requestPreciseReading() {
        guard isAuthorized else { return }
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.requestLocation()
    }

    /// Crossing a boundary only wakes the app for a fresh reading; the geofence rules decide what it means.
    /// Only one monitor with a given name may be open, so it is made once and its places are changed in place.
    private func watch(_ places: [Place]) {
        watched = places
        let previous = placesTask
        placesTask = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            let monitor = await placeMonitor()
            for identifier in await monitor.identifiers { await monitor.remove(identifier) }
            // The system follows twenty regions per app.
            for place in places.prefix(20) {
                let centre = CLLocationCoordinate2D(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude)
                await monitor.add(CLMonitor.CircularGeographicCondition(center: centre, radius: place.radius), identifier: place.id)
            }
        }
    }

    private func placeMonitor() async -> CLMonitor {
        if let monitor { return monitor }
        let monitor = await CLMonitor("KidGuardPlaces")
        self.monitor = monitor
        monitorTask = Task { [weak self] in
            do {
                for try await event in await monitor.events where event.state != .unknown {
                    guard let self, self.isRunning else { continue }
                    self.manager.requestLocation()
                }
            } catch {}
        }
        return monitor
    }

    // MARK: CLLocationManagerDelegate

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last, last.horizontalAccuracy >= 0 else { return }
        let point = Coordinate(last.coordinate.latitude, last.coordinate.longitude)
        report(point, last.horizontalAccuracy, last.timestamp)
    }

    #if os(iOS)
    nonisolated func locationManager(_ manager: CLLocationManager, didVisit visit: CLVisit) {
        let date = visit.departureDate == .distantFuture ? visit.arrivalDate : visit.departureDate
        guard date != .distantPast else { return }
        report(Coordinate(visit.coordinate.latitude, visit.coordinate.longitude), visit.horizontalAccuracy, date)
    }
    #endif

    private nonisolated func report(_ point: Coordinate, _ accuracy: Double, _ date: Date) {
        Task { @MainActor in
            #if os(macOS)
            self.manager.stopUpdatingLocation()
            #endif
            self.manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
            self.onReading?(point, accuracy, date)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {}

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.onAuthorizationChange?() }
    }
}
