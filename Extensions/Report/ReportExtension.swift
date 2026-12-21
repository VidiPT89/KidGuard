import DeviceActivity
import ExtensionKit
import KidGuardCore
import SwiftUI

extension DeviceActivityReport.Context {
    static let today = Self("today")
}

/// Shows the use of each app. The system draws this apart from the app, and the numbers never leave it.
@main
struct ReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        TodayReport { TodayView(apps: $0) }
    }
}

struct AppUse: Identifiable, Sendable {
    let id: Int
    let name: String
    let minutes: Int
}

/// The system calls this off the main actor.
nonisolated struct TodayReport: DeviceActivityReportScene {
    let context = DeviceActivityReport.Context.today
    let content: ([AppUse]) -> TodayView

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> [AppUse] {
        var seconds: [String: TimeInterval] = [:]
        for await device in data {
            for await segment in device.activitySegments {
                for await category in segment.categories {
                    for await app in category.applications {
                        seconds[app.application.localizedDisplayName ?? "", default: 0] += app.totalActivityDuration
                    }
                }
            }
        }
        return seconds.filter { !$0.key.isEmpty && $0.value >= 60 }.sorted { $0.value > $1.value }.prefix(12).enumerated()
            .map { AppUse(id: $0.offset, name: $0.element.key, minutes: Int($0.element.value / 60)) }
    }
}

struct TodayView: View {
    let apps: [AppUse]

    nonisolated init(apps: [AppUse]) { self.apps = apps }

    var body: some View {
        let strings = SharedContainer.strings
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.m) {
                if apps.isEmpty { Text(strings("report.empty")).foregroundStyle(Theme.secondary) }
                ForEach(apps) { app in
                    VStack(alignment: .leading, spacing: Theme.Space.xs) {
                        HStack {
                            Text(app.name).font(.body.weight(.medium))
                            Spacer()
                            Text(Strings.duration(app.minutes)).foregroundStyle(Theme.secondary).monospacedDigit()
                        }
                        ProgressView(value: Double(app.minutes), total: Double(max(apps.first?.minutes ?? 1, 1))).tint(Theme.brand)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(Theme.Space.l)
        }
        .foregroundStyle(Theme.text)
    }
}
