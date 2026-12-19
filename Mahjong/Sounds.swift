import AVFAudio

final class Sounds {
    enum Effect: CaseIterable {
        case select, discard, draw, call, win

        var tones: [(Double, Double)] {
            switch self {
            case .select: return [(0, 1140)]
            case .discard: return [(0, 650), (0.026, 975)]
            case .draw: return [(0, 755)]
            case .call: return [(0, 620), (0.042, 815), (0.11, 1050)]
            case .win: return [(0, 523), (0.12, 659), (0.24, 784), (0.36, 1046)]
            }
        }
    }

    var muted = UserDefaults.standard.bool(forKey: "muted") {
        didSet {
            UserDefaults.standard.set(muted, forKey: "muted")
            if muted {
                stopVoice()
                for player in players.values { player.stop() }
            }
        }
    }

    private var players: [Effect: AVAudioPlayer] = [:]
    private var voice: AVAudioPlayer?
    private var winVoice: AVAudioPlayer?

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    func play(_ effect: Effect) {
        guard !muted else { return }
        if players[effect] == nil { players[effect] = try? AVAudioPlayer(data: sound(effect)) }
        players[effect]?.currentTime = 0
        players[effect]?.play()
    }

    func announce(_ tile: Tile, seat: Int) {
        voice = playVoice(String(format: "call%d-%02d", seat, tile), delay: 0.05)
    }

    func announceWin(seat: Int) {
        // Let the discard finish even when the winner taps immediately.
        let remaining = voice.flatMap { $0.isPlaying ? $0.duration - $0.currentTime : nil } ?? 0
        winVoice = playVoice("win\(seat)", delay: max(0.36, remaining + 0.08))
    }

    private func playVoice(_ name: String, delay: TimeInterval) -> AVAudioPlayer? {
        guard !muted else { return nil }
        // Each seat has its own offline Mandarin voice, even on devices without Chinese system voices.
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a"),
            let player = try? AVAudioPlayer(contentsOf: url)
        else {
            assertionFailure("Missing voice: \(name)")
            return nil
        }
        player.play(atTime: player.deviceCurrentTime + delay)
        return player
    }

    func stopVoice() {
        voice?.stop()
        voice = nil
        winVoice?.stop()
        winVoice = nil
    }

    // A pair of short, inharmonic transients gives a tile its click without an audio asset.
    private func sound(_ effect: Effect) -> Data {
        let rate = 22050
        let ringing = effect == .win
        var samples = [Int16](repeating: 0, count: Int((ringing ? 1.1 : 0.24) * Double(rate)))
        for (delay, pitch) in effect.tones {
            let start = Int(delay * Double(rate))
            for i in start..<samples.count {
                let time = Double(i - start) / Double(rate)
                let phase = time * 2 * Double.pi * pitch
                let wave = sin(phase) + 0.53 * sin(phase * 2.43) + 0.21 * sin(phase * 4.7)
                let envelope = exp(-time * (ringing ? 6 : 75)) * min(1, time * 3500)
                samples[i] += Int16(wave * envelope * (ringing ? 4200 : 7700))
            }
        }
        let byteCount = samples.count * 2
        var wav = Data()
        func word(_ x: Int, width: Int = 4) {
            for i in 0..<width { wav.append(UInt8(truncatingIfNeeded: x >> (8 * i))) }
        }
        wav.append(contentsOf: "RIFF".utf8)
        word(36 + byteCount)
        wav.append(contentsOf: "WAVEfmt ".utf8)
        word(16)
        word(1, width: 2)
        word(1, width: 2)
        word(rate)
        word(rate * 2)
        word(2, width: 2)
        word(16, width: 2)
        wav.append(contentsOf: "data".utf8)
        word(byteCount)
        samples.withUnsafeBytes { wav.append(contentsOf: $0) }
        return wav
    }
}
