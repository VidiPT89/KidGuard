import DeviceActivity
import KidGuardCore

/// Woken by the system at each boundary and threshold, whether or not the app is running.
final class MonitorExtension: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        if activity == ScreenTimeRules.day, ScreenTimeRules.usage().total == 0 {
            // A new day has its own limit, so the thresholds are set again. Saving the count first stops this from repeating.
            let counted = ScreenTimeRules.usage()
            if SharedContainer.defaults.string(forKey: "monitoredDay") != counted.day.description {
                SharedContainer.defaults.set(counted.day.description, forKey: "monitoredDay")
                ScreenTimeRules.save(counted)
                try? ScreenTimeRules.startMonitoring()
            }
        }
        ScreenTimeRules.applyShields()
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        ScreenTimeRules.applyShields()
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        ScreenTimeRules.thresholdReached(event.rawValue)
    }
}
