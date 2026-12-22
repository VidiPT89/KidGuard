import DeviceActivity
import KidGuardCore
import UserNotifications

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
        // Several pauses, grants and blocks can end at different times, and only the first was being watched.
        if ScreenTimeRules.endReached(activity) {
            // The system may wake the extension a moment early; looking a few seconds ahead keeps a moved bedtime
            // from being judged just before it starts, and then never looked at again.
            let soon = Date().addingTimeInterval(3)
            ScreenTimeRules.applyShields(now: soon)
            try? ScreenTimeRules.startMonitoring(now: soon)
            ScreenTimeRules.movedScheduleComing(now: soon).map(warn)
        } else {
            ScreenTimeRules.applyShields()
        }
    }

    override func eventDidReachThreshold(_ event: DeviceActivityEvent.Name, activity: DeviceActivityName) {
        super.eventDidReachThreshold(event, activity: activity)
        ScreenTimeRules.thresholdReached(event.rawValue).forEach(warn)
    }

    override func intervalWillStartWarning(for activity: DeviceActivityName) {
        super.intervalWillStartWarning(for: activity)
        ScreenTimeRules.scheduleComing(activity).map(warn)
    }

    private func warn(_ warning: TimeWarning) {
        let content = UNMutableNotificationContent()
        content.title = "KidGuard"
        content.body = WarningText.describe(warning, SharedContainer.strings)
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "time-warning", content: content, trigger: nil))
    }
}
