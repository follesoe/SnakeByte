import AVFoundation
import SnakeByteArt

/// The music that goes on and on, and the effects.
@MainActor final class Sound {
    nonisolated enum Tune: String, CaseIterable, Codable {
        case king, slither, fugue, storm, newworld, moonlight

        /// Another one after every six mazes
        static func of(maze: Int) -> Tune { [.king, .slither, .fugue, .storm, .newworld][min((maze - 1) / 6, 4)] }
    }

    enum Effect: String, CaseIterable {
        case bite, gate, late, crash, climb, perfect, over, tick, start
    }

    /// Two of these take turns, so that one tune fades out while the next one begins.
    private final class Deck {
        let player = AVAudioPlayerNode()
        var volume: Float = 0, target: Float = 0
        var round = 0
    }

    private struct Voice {
        let player = AVAudioPlayerNode(), speed = AVAudioUnitVarispeed()
    }

    private let engine = AVAudioEngine()
    private let decks = [Deck(), Deck()]
    private let voices = (0..<6).map { _ in Voice() }
    private var files: [Tune: AVAudioFile] = [:]
    private var effects: [Effect: AVAudioPCMBuffer] = [:]
    private var playing = 0, nextVoice = 0
    private(set) var tune: Tune?
    /// For pictures of the game: `-silent YES`
    private let isSilent = UserDefaults.standard.bool(forKey: "silent")
    private var isDucked = false

    /// Somebody listens to music of their own.
    private var othersPlay: Bool {
        #if os(macOS)
        false
        #else
        AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        #endif
    }

    var hasEffects = true

    init() {
        for tune in Tune.allCases {
            if let url = Bundle.main.url(forResource: tune.rawValue, withExtension: "m4a") { files[tune] = try? AVAudioFile(forReading: url) }
        }
        for effect in Effect.allCases {
            guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "wav"), let file = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
            else { continue }
            try? file.read(into: buffer)
            effects[effect] = buffer
        }
        // a little of the hall around the effects
        let hall = AVAudioUnitReverb()
        hall.loadFactoryPreset(.largeHall)
        hall.wetDryMix = 16
        engine.attach(hall)
        try? engine.connectNode(hall, to: engine.mainMixerNode, format: nil)
        let hallMixer = AVAudioMixerNode()
        engine.attach(hallMixer)
        try? engine.connectNode(hallMixer, to: hall, format: nil)
        for voice in voices {
            engine.attach(voice.player)
            engine.attach(voice.speed)
            let format = effects.values.first?.format
            try? engine.connectNode(voice.player, to: voice.speed, format: format)
            try? engine.connectNode(voice.speed, to: hallMixer, format: format)
        }
        for deck in decks {
            engine.attach(deck.player)
            try? engine.connectNode(deck.player, to: engine.mainMixerNode, format: files.values.first?.processingFormat)
        }
        #if !os(macOS)
        // other people's music goes on, and the switch on the side of the phone works
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        #endif
    }

    /// After a telephone call, or when the headphones are gone, the engine has stopped.
    func wake() {
        guard !engine.isRunning, !isSilent else { return }
        #if !os(macOS)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        try? engine.start()
        again()
    }

    func sleep() {
        engine.pause()
    }

    private func again() {
        let wanted = tune
        tune = nil
        play(wanted)
    }

    func play(_ next: Tune?) {
        guard next != tune else { return }
        tune = next
        decks[playing].target = 0
        guard !othersPlay, engine.isRunning, let next, let file = files[next] else { return }
        playing = 1 - playing
        let deck = decks[playing]
        deck.player.stop()
        deck.round += 1
        deck.volume = 0
        deck.target = 1
        deck.player.volume = 0
        // the next time around is ready long before this one ends
        repeats(file, on: deck, round: deck.round)
        repeats(file, on: deck, round: deck.round)
        try? deck.player.playAudio()
    }

    private func repeats(_ file: AVAudioFile, on deck: Deck, round: Int) {
        deck.player.scheduleSegment(file, startingFrame: 0, frameCount: AVAudioFrameCount(file.length), at: nil, completionCallbackType: .dataConsumed) { _ in
            Task { @MainActor in
                if deck.round == round && deck.target > 0 { self.repeats(file, on: deck, round: round) }
            }
        }
    }

    /// The music is quieter during a pause.
    func duck(_ isDucked: Bool) { self.isDucked = isDucked }

    func frame(_ time: Float) {
        for deck in decks {
            let target = deck.target * (isDucked ? 0.35 : 1) * 0.62
            guard deck.volume != target else {
                if target == 0 && deck.player.isPlaying && deck.target == 0 { deck.player.stop() }
                continue
            }
            let step = time * (target > deck.volume ? 2.2 : 1.1)
            deck.volume = target > deck.volume ? min(target, deck.volume + step) : max(target, deck.volume - step)
            deck.player.volume = deck.volume
        }
    }

    func play(_ effect: Effect, speed: Float = 1, volume: Float = 0.85) {
        guard hasEffects, engine.isRunning, let buffer = effects[effect] else { return }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.speed.rate = speed
        voice.player.volume = volume
        voice.player.stop()
        voice.player.scheduleBuffer(buffer)
        try? voice.player.playAudio()
    }
}
