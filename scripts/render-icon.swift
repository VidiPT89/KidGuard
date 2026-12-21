// Draws the app icon and the asset catalogue from the same shapes the app uses.
// Run with scripts/make-icon.sh.
import SwiftUI

struct Icon: View {
    var rounded: Bool
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x2B1D15), Color(hex: 0x120D0A)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.flame.opacity(0.55), .clear], center: .init(x: 0.5, y: 0.45), startRadius: 10, endRadius: 560)
            Mascot(mood: .happy, showsShield: false).frame(width: 690, height: 690).offset(y: -104)
            ZStack {
                ShieldShape().fill(Theme.cream).frame(width: 424, height: 474)
                ShieldMark().frame(width: 376)
            }
            .shadow(color: .black.opacity(0.4), radius: 26, y: 12)
            .offset(y: 226)
        }
        .frame(width: 1024, height: 1024)
        .clipShape(RoundedRectangle(cornerRadius: rounded ? 229 : 0, style: .continuous))
    }
}

@MainActor func write(_ view: some View, points: CGFloat, to path: String) throws {
    let renderer = ImageRenderer(content: view.frame(width: 1024, height: 1024).scaleEffect(points / 1024).frame(width: points, height: points))
    guard let image = renderer.cgImage,
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { fatalError("Could not draw \(path)") }
    try data.write(to: URL(fileURLWithPath: path))
}

@main struct Main {
    @MainActor static func main() throws {
        let set = "Shared/Resources/Assets.xcassets/AppIcon.appiconset"
        try FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
        var images = [["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "ios-1024.png"]]
        try write(Icon(rounded: false), points: 1024, to: "\(set)/ios-1024.png")
        // Mac icons keep a margin around the rounded square.
        let mac = Icon(rounded: true).scaleEffect(824.0 / 1024)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let name = "mac-\(size)@\(scale)x.png"
                try write(mac, points: CGFloat(size * scale), to: "\(set)/\(name)")
                images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(scale)x", "filename": name])
            }
        }
        let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
        try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: "\(set)/Contents.json"))
        try write(Icon(rounded: true), points: 512, to: "docs/icon.png")
    }
}
