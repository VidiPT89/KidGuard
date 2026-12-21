import AVFoundation
#if os(iOS)
import UIKit
#endif

/// Haptics and short synthesised sounds. Both can be turned off in Settings.
@MainActor
enum Feedback {
    enum Cue { case tap, success, celebrate, warning, lock }

    private static var player: AVAudioPlayer?
    private static var cache: [Cue: Data] = [:]

    static func play(_ cue: Cue) {
        haptic(cue)
        guard cue != .tap, Preferences.shared.sounds, !LaunchOptions.uiTesting else { return }
        #if os(iOS)
        // Ambient respects the silent switch and does not stop other audio.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        #endif
        let data = cache[cue] ?? wave(notes(cue))
        cache[cue] = data
        player = try? AVAudioPlayer(data: data)
        player?.volume = 0.35
        player?.play()
    }

    static func haptic(_ cue: Cue) {
        #if os(iOS)
        guard Preferences.shared.haptics else { return }
        switch cue {
        case .tap: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .success, .celebrate: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .lock: UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        }
        #endif
    }

    /// Frequency and start time of each note, in hertz and seconds.
    private static func notes(_ cue: Cue) -> [(Double, Double)] {
        switch cue {
        case .tap: []
        case .success: [(659, 0), (880, 0.09)]
        case .celebrate: [(523, 0), (659, 0.09), (784, 0.18), (1047, 0.27)]
        case .warning: [(440, 0), (349, 0.14)]
        case .lock: [(196, 0), (147, 0.05)]
        }
    }

    private static func wave(_ notes: [(Double, Double)]) -> Data {
        let rate = 22_050.0, length = (notes.map(\.1).max() ?? 0) + 0.35
        let samples = (0..<Int(rate * length)).map { index -> Int16 in
            let time = Double(index) / rate
            let value = notes.reduce(0.0) { sum, note in
                let local = time - note.1
                guard local >= 0 else { return sum }
                let envelope = min(1, local / 0.008) * exp(-local * 11)
                return sum + envelope * (sin(2 * .pi * note.0 * local) + 0.25 * sin(4 * .pi * note.0 * local))
            }
            return Int16(max(-1, min(1, value * 0.5)) * 32_000)
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(36 + bytes); data.append(contentsOf: Array("WAVEfmt ".utf8))
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(bytes)
        samples.forEach { put($0) }
        return data
    }
}
