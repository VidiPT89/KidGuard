import Foundation

/// The colour values behind the interface, kept here so their contrast can be tested.
public enum Palette {
    public struct Pair: Sendable {
        public let light: UInt32, dark: UInt32
        public init(_ light: UInt32, _ dark: UInt32) { self.light = light; self.dark = dark }
    }

    public static let background = Pair(0xFBF6EF, 0x14100D)
    public static let surface = Pair(0xFFFFFF, 0x211A15)
    public static let raised = Pair(0xF4EBDF, 0x2F261F)
    public static let text = Pair(0x1C1512, 0xFBF3EA)
    public static let secondaryText = Pair(0x65574C, 0xC4B4A5)
    /// Text and symbols in the brand colour.
    public static let brand = Pair(0xB04A08, 0xFFA552)
    /// Behind white text.
    public static let brandFill = Pair(0xB04A08, 0xB8500C)
    public static let trust = Pair(0x1F5AA8, 0x8CBBFF)
    public static let good = Pair(0x1C7046, 0x6BDBA0)
    public static let danger = Pair(0xB3261E, 0xFF9C92)
    public static let onFill: UInt32 = 0xFFFFFF
    public static let dangerFill: UInt32 = 0xB3261E

    public static func pair(for tint: Tint) -> Pair {
        switch tint {
        case .orange: brand
        case .amber: Pair(0x8A5B00, 0xFFC94D)
        case .blue: trust
        case .green: good
        case .red: danger
        case .violet: Pair(0x6B45A8, 0xC9A9FF)
        case .teal: Pair(0x0B6B70, 0x6CD9DD)
        case .pink: Pair(0xA8326E, 0xFF9FCB)
        }
    }

    public static func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        func luminance(_ hex: UInt32) -> Double {
            let channels = [16, 8, 0].map { shift -> Double in
                let value = Double((hex >> UInt32(shift)) & 0xFF) / 255
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }
}
