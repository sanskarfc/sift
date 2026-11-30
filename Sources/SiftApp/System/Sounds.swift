import AVFoundation

/// Three soft "drop" sounds made in code (no audio files): a short sine with a falling pitch and a fast decay.
/// Filed: one drop. Held: two quieter, lower drops. Undo: one drop that rises instead.
@MainActor
final class Sounds {
    static let shared = Sounds()
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var cache: [String: AVAudioPCMBuffer] = [:]

    private init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    func play(_ sound: DropSound, volume: Double) {
        guard let buffer = buffer(sound) else { return }
        do {
            if !engine.isRunning { try engine.start() }
            player.volume = Float(max(0, min(1, volume)))
            player.scheduleBuffer(buffer, at: nil, options: .interrupts)
            if !player.isPlaying { player.play() }
        } catch {}
    }

    /// Exposed for tests and `Sift --render-sound`: the raw samples for one sound.
    static func samples(_ sound: DropSound, rate: Double = 44_100) -> [Float] {
        switch sound {
        case .filed: return drop(from: 1250, to: 620, length: 0.16, gain: 0.32, rate: rate)
        case .undo: return drop(from: 560, to: 1100, length: 0.16, gain: 0.28, rate: rate)
        case .held:
            let a = drop(from: 900, to: 520, length: 0.12, gain: 0.22, rate: rate)
            let gap = [Float](repeating: 0, count: Int(0.06 * rate))
            return a + gap + drop(from: 760, to: 440, length: 0.14, gain: 0.18, rate: rate)
        }
    }

    /// A water-drop-like blip: exponential pitch glide, quick attack, exponential decay, plus a faint octave.
    static func drop(from f0: Double, to f1: Double, length: Double, gain: Double, rate: Double) -> [Float] {
        let n = Int(length * rate)
        var out = [Float](repeating: 0, count: n)
        var phase = 0.0
        for i in 0..<n {
            let t = Double(i) / rate, x = t / length
            let f = f0 * pow(f1 / f0, x)
            phase += 2 * .pi * f / rate
            let attack = min(1, t / 0.004)
            let env = attack * exp(-5.5 * x)
            out[i] = Float(gain * env * (sin(phase) + 0.18 * sin(2 * phase)))
        }
        return out
    }

    private func buffer(_ sound: DropSound) -> AVAudioPCMBuffer? {
        let key = "\(sound)"
        if let b = cache[key] { return b }
        let s = Self.samples(sound, rate: format.sampleRate)
        guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count)) else { return nil }
        b.frameLength = AVAudioFrameCount(s.count)
        s.withUnsafeBufferPointer { src in b.floatChannelData![0].update(from: src.baseAddress!, count: s.count) }
        cache[key] = b
        return b
    }
}
