// Makes the app icon, the in-app logo and the README picture from docs/icon-source.png.
// Run with scripts/make-icon.sh. Given a new picture of the icon on a plain background
// (scripts/make-icon.sh picture.jpeg), it first cuts the icon out into docs/icon-source.png.
import AppKit
import CoreGraphics

let source = "docs/icon-source.png"

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

/// The picture shows the icon on a light background; this finds the dark square in the middle.
func plate(of image: CGImage) -> CGImage {
    let width = image.width, height = image.height
    // The context owns its memory, which is read once the picture is drawn into it.
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fail("No context") }
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let memory = context.data else { fail("No pixels") }
    let pixels = UnsafeBufferPointer(start: memory.assumingMemoryBound(to: UInt8.self), count: width * height * 4)
    func isDark(_ x: Int, _ y: Int) -> Bool {
        let index = (y * width + x) * 4
        return (Int(pixels[index]) + Int(pixels[index + 1]) + Int(pixels[index + 2])) / 3 < 110
    }
    // A row or column belongs to the square once most of its middle is dark.
    let rows = (0..<height).filter { y in stride(from: width / 4, to: width * 3 / 4, by: 4).filter { isDark($0, y) }.count > width / 16 }
    let columns = (0..<width).filter { x in stride(from: height / 4, to: height * 3 / 4, by: 4).filter { isDark(x, $0) }.count > height / 16 }
    guard let top = rows.first, let bottom = rows.last, let left = columns.first, let right = columns.last else { fail("No icon found in \(source)") }
    let side = min(bottom - top, right - left)
    // Rows count from the top in the buffer, and so does cropping.
    // A little inside the edge, which carries a thin light rim.
    let rect = CGRect(x: left + (right - left - side) / 2, y: top + (bottom - top - side) / 2, width: side, height: side).insetBy(dx: CGFloat(side) * 0.01, dy: CGFloat(side) * 0.01)
    guard let cropped = image.cropping(to: rect) else { fail("Could not crop") }
    return cropped
}

/// The square filled to its corners, which the systems round themselves on iPhone and iPad.
func fullSquare(_ plate: CGImage, size: Int) -> CGImage {
    let context = canvas(size, opaque: true)
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    // The picture's own rounded corners are filled with its darkest blue; the system's mask hides them anyway.
    context.setFillColor(CGColor(srgbRed: 0.07, green: 0.12, blue: 0.29, alpha: 1))
    context.fill(rect)
    context.saveGState()
    context.addPath(CGPath(roundedRect: rect.insetBy(dx: 3, dy: 3), cornerWidth: CGFloat(size) * 0.16, cornerHeight: CGFloat(size) * 0.16, transform: nil))
    context.clip()
    context.interpolationQuality = .high
    context.draw(plate, in: rect)
    context.restoreGState()
    return context.makeImage()!
}

/// A Mac icon: the rounded square at 824 of 1024, with a soft shadow in the margin.
func macIcon(_ square: CGImage, size: Int) -> CGImage {
    let context = canvas(size)
    let scale = CGFloat(size) / 1024
    let rect = CGRect(x: 100 * scale, y: 100 * scale + 6 * scale, width: 824 * scale, height: 824 * scale)
    let path = CGPath(roundedRect: rect, cornerWidth: 185 * scale, cornerHeight: 185 * scale, transform: nil)
    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: CGColor(gray: 0, alpha: 0.3))
    context.addPath(path)
    context.setFillColor(CGColor(srgbRed: 0.07, green: 0.12, blue: 0.29, alpha: 1))
    context.fillPath()
    context.restoreGState()
    context.addPath(path)
    context.clip()
    context.interpolationQuality = .high
    context.draw(square, in: rect)
    return context.makeImage()!
}

/// Opaque for iPhone and iPad, whose icon must have no alpha channel; with alpha for the Mac's margin.
func canvas(_ size: Int, opaque: Bool = false) -> CGContext {
    let alpha: CGImageAlphaInfo = opaque ? .noneSkipLast : .premultipliedLast
    guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: alpha.rawValue) else { fail("No canvas") }
    return context
}

func resized(_ image: CGImage, _ size: Int) -> CGImage {
    let context = canvas(size, opaque: true)
    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    return context.makeImage()!
}

func write(_ image: CGImage, to path: String) {
    guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { fail("Could not encode \(path)") }
    do { try data.write(to: URL(fileURLWithPath: path)) } catch { fail("Could not write \(path)") }
}

func load(_ path: String) -> CGImage {
    guard let image = NSImage(contentsOfFile: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { fail("Missing \(path)") }
    return image
}

if CommandLine.arguments.count > 1 {
    // Written again from the pixels alone, so nothing else from the original file comes along.
    let cut = plate(of: load(CommandLine.arguments[1]))
    write(fullSquare(cut, size: cut.width), to: source)
}
let square = resized(load(source), 1024)

let set = "Shared/Resources/Assets.xcassets/AppIcon.appiconset"
try FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
var images: [[String: String]] = [["idiom": "universal", "platform": "ios", "size": "1024x1024", "filename": "ios-1024.png"]]
write(square, to: "\(set)/ios-1024.png")
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "mac-\(size)@\(scale)x.png"
        write(macIcon(square, size: size * scale), to: "\(set)/\(name)")
        images.append(["idiom": "mac", "size": "\(size)x\(size)", "scale": "\(scale)x", "filename": name])
    }
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: "\(set)/Contents.json"))

// The logo inside the app, rounded there by the view that shows it.
let logo = "Shared/Resources/Assets.xcassets/Logo.imageset"
try FileManager.default.createDirectory(atPath: logo, withIntermediateDirectories: true)
write(resized(square, 512), to: "\(logo)/logo.png")
let logoContents: [String: Any] = ["images": [["idiom": "universal", "filename": "logo.png"]], "info": ["author": "xcode", "version": 1]]
try JSONSerialization.data(withJSONObject: logoContents, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: "\(logo)/Contents.json"))

write(macIcon(square, size: 512), to: "docs/icon.png")
