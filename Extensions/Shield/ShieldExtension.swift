import KidGuardCore
import ManagedSettings
import ManagedSettingsUI
import SwiftUI
import UIKit

/// Dresses the system's block screen in the app's own look.
final class ShieldExtension: ShieldConfigurationDataSource {
    override func configuration(shielding application: Application) -> ShieldConfiguration { make(for: application.token) }
    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration { make(for: application.token) }
    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration { make(for: nil) }
    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration { make(for: nil) }

    private func make(for token: ApplicationToken?) -> ShieldConfiguration {
        let strings = SharedContainer.strings
        let status = ScreenTimeRules.status()
        let group = token.flatMap { token in
            let chosen = ScreenTimeRules.selections
            return status?.groups.first { $0.isBlocked && chosen[$0.id]?.applicationTokens.contains(token) == true }
        }
        let reason: String = switch status?.state {
        case .paused: strings("block.paused")
        case .schedule(let window) where window.schedule.kind == .bedtime: strings("block.bedtime")
        case .schedule: strings("block.schedule")
        case .limitReached: strings("block.limit")
        default: group.map { strings("block.group", $0.group.name) } ?? strings("block.app")
        }
        let asleep = if case .schedule(let window) = status?.state { window.schedule.kind == .bedtime } else { false }
        return ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterial,
            backgroundColor: UIColor(Theme.background).withAlphaComponent(0.85),
            icon: Self.mascot(asleep ? .asleep : .alert),
            title: .init(text: strings("block.title"), color: UIColor(Theme.text)),
            subtitle: .init(text: reason, color: UIColor(Theme.secondary)),
            primaryButtonLabel: .init(text: strings("block.close"), color: UIColor(Theme.onFill)),
            primaryButtonBackgroundColor: UIColor(Theme.brandFill),
            secondaryButtonLabel: .init(text: strings("block.ask"), color: UIColor(Theme.brand)))
    }

    /// The system may call from any thread, and drawing needs the main one.
    private static func mascot(_ mood: Mascot.Mood) -> UIImage? {
        let draw: @Sendable () -> UIImage? = {
            MainActor.assumeIsolated {
                let renderer = ImageRenderer(content: Mascot(mood: mood).frame(width: 120, height: 120))
                renderer.scale = 3
                return renderer.uiImage
            }
        }
        return Thread.isMainThread ? draw() : DispatchQueue.main.sync(execute: draw)
    }
}
