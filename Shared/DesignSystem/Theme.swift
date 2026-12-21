import KidGuardCore
import SwiftUI

/// Every visual constant of the app: colours, spacing, corners, shadows and motion.
enum Theme {
    static let background = Color(Palette.background)
    static let surface = Color(Palette.surface)
    static let raised = Color(Palette.raised)
    static let text = Color(Palette.text)
    static let secondary = Color(Palette.secondaryText)
    static let brand = Color(Palette.brand)
    static let brandFill = Color(Palette.brandFill)
    static let trust = Color(Palette.trust)
    static let good = Color(Palette.good)
    static let danger = Color(Palette.danger)
    static let dangerFill = Color(hex: Palette.dangerFill)
    static let onFill = Color(hex: Palette.onFill)

    static let ember = Color(hex: 0xC2540A)
    static let flame = Color(hex: 0xE8750F)
    static let amber = Color(hex: 0xFFB43A)
    static let night = Color(hex: 0x1C1512)
    static let cream = Color(hex: 0xFFF3DF)

    static let brandGradient = LinearGradient(colors: [amber, flame, ember], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let buttonGradient = LinearGradient(colors: [Color(hex: 0xBE550C), Color(hex: 0xA24206)], startPoint: .top, endPoint: .bottom)

    enum Space {
        static let xs: CGFloat = 4, s: CGFloat = 8, m: CGFloat = 12, l: CGFloat = 16, xl: CGFloat = 24, xxl: CGFloat = 36
    }

    enum Radius {
        static let small: CGFloat = 12, card: CGFloat = 22, hero: CGFloat = 30
    }

    enum Shadow {
        static let color = Color.black.opacity(0.08)
        static let radius: CGFloat = 12, y: CGFloat = 5
    }

    enum Motion {
        static let quick = Animation.snappy(duration: 0.25)
        static let smooth = Animation.smooth(duration: 0.4)
        static let spring = Animation.spring(response: 0.55, dampingFraction: 0.72)
        static let introLength = 2.5
        static let reducedIntroLength = 1.0
    }

    static let minimumTarget: CGFloat = 44

    /// Calm while there is plenty left, amber near the end, red when it runs out.
    static func ringColors(progress: Double) -> [Color] {
        switch progress {
        case ..<0.7: [Color(hex: 0x3E8FE0), Color(hex: 0x2FB488)]
        case ..<0.9: [amber, flame]
        default: [flame, Color(hex: 0xD6362B)]
        }
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }

    init(_ pair: Palette.Pair) {
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { appearance in
            NSColor(Color(hex: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? pair.dark : pair.light))
        })
        #else
        self.init(uiColor: UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? pair.dark : pair.light)) })
        #endif
    }
}

extension Tint {
    var color: Color { Color(Palette.pair(for: self)) }
}

extension Font {
    static func display(_ style: TextStyle, _ weight: Weight = .bold) -> Font { .system(style, design: .rounded, weight: weight) }
}
