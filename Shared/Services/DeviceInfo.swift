import Foundation
import KidGuardCore
#if os(iOS)
import UIKit
#else
import IOKit.ps
#endif

@MainActor
enum DeviceInfo {
    #if os(iOS)
    static var name: String { UIDevice.current.name }
    static var model: Device.Model { UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone }
    static var battery: Double? {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let level = UIDevice.current.batteryLevel
        return level < 0 ? nil : Double(level)
    }
    #else
    static var name: String { Host.current().localizedName ?? "Mac" }
    static let model = Device.Model.mac
    static var battery: Double? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  let level = details[kIOPSCurrentCapacityKey] as? Double, let full = details[kIOPSMaxCapacityKey] as? Double, full > 0 else { continue }
            return level / full
        }
        return nil
    }
    #endif
}
