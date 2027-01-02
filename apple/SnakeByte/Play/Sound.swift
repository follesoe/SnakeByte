import AVFoundation
import SnakeByteArt

/// The music that goes on and on, and the effects.
@MainActor final class Sound {
    /// Every world has a piece of its own.
    nonisolated enum Tune: String, CaseIterable, Decodable {
        case meadow, island, garden, desert, lake, autumn, volcano, snow, cave, castle

        static let title = Tune.meadow

        /// There are three mazes in a world.
        static func of(maze: Int) -> Tune { allCases[max(0, min(allCases.count - 1, (maze - 1) / 3))] }

        /// How many semitones its major key is above C, or that of the same notes, when it is in minor. Those far above are taken an octave lower.
        var key: Int {
            switch self {
            case .meadow: 4
            case .island, .autumn: 5
            case .garden: 2
            case .desert, .volcano, .cave: 0
            case .lake, .snow: -5
            case .castle: -2
            }
        }
    }

    enum Effect: String, CaseIterable {
        case bite, note, gate, late, crash, climb, perfect, over, tick, start

        /// These are written in C, and are played in the key of the music.
        var isInKey: Bool { [.note, .gate, .climb, .perfect, .over, .start].contains(self) }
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
    private let voices = (0..<8).map { _ in Voice() }
    private var files: [Tune: AVAudioFile] = [:]
    private var effects: [Effect: AVAudioPCMBuffer] = [:]
    private var playing = 0, nextVoice = 0
    private(set) var tune: Tune?
    /// For pictures of the game: `-silent YES`
    private let isSilent = UserDefaults.standard.bool(forKey: "silent")
    private var isDucked = false

    /// Somebody listens to music of their own, and then only the effects of the game are heard. A Mac does not tell.
    private(set) var othersPlay = false

    /// Whether the player wants to hear the music of the game. The effects stay.
    var hasMusic = true {
        didSet { if hasMusic != oldValue { again() } }
    }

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
        // room for an apple and a note on top of the music
        engine.mainMixerNode.outputVolume = 0.8
        #if !os(macOS)
        // other people's music goes on, and the switch on the side of the phone works
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        // it may also begin or end in the middle of a maze
        NotificationCenter.default.addObserver(forName: AVAudioSession.silenceSecondaryAudioHintNotification, object: nil, queue: .main) { [weak self] news in
            let type = (news.userInfo?[AVAudioSessionSilenceSecondaryAudioHintTypeKey] as? UInt).flatMap(AVAudioSession.SilenceSecondaryAudioHintType.init)
            MainActor.assumeIsolated { self?.hear(others: type == .begin) }
        }
        #endif
    }

    /// After a telephone call, or when the headphones are gone, the engine has stopped.
    func wake() {
        guard !engine.isRunning, !isSilent else { return }
        #if !os(macOS)
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        try? engine.start()
        #if !os(macOS)
        othersPlay = AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        #endif
        again()
    }

    func sleep() {
        engine.pause()
    }

    func hear(others: Bool) {
        guard others != othersPlay else { return }
        othersPlay = others
        again()
    }

    private func again() {
        let wanted = tune
        tune = nil
        play(wanted)
    }

    func play(_ next: Tune?) {
        #if DEBUG
        if isFilm { return }
        #endif
        guard next != tune else { return }
        tune = next
        decks[playing].target = 0
        guard hasMusic, !othersPlay, engine.isRunning, let next, let file = files[next] else { return }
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

    /// The first apple of a maze has a low note, and with each one it goes up the scale of the music, to the tenth two octaves higher.
    func bite(_ number: Int) {
        play(.bite)
        play(.note, up: Self.scale[max(0, min(Self.scale.count, number) - 1)] - 12, volume: 0.8)
    }
    private static let scale = [0, 2, 4, 7, 9, 12, 14, 16, 19, 24]

    /// `up` is how many semitones higher than it is written.
    func play(_ effect: Effect, up: Int = 0, volume: Float = 0.85) {
        #if DEBUG
        if isOff { return }
        #endif
        guard engine.isRunning, let buffer = effects[effect] else { return }
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.speed.rate = pow(2, Float(up + (effect.isInKey ? (tune ?? .title).key : 0)) / 12)
        voice.player.volume = volume
        voice.player.stop()
        voice.player.scheduleBuffer(buffer)
        try? voice.player.playAudio()
    }

    #if DEBUG
    // MARK: For a film

    /// It has the same music from its first picture to its last one.
    private var isFilm = false
    /// Nothing of what happens is heard.
    var isOff = false

    /// From now on `take` gets what there is to hear, and no loudspeaker. The tune begins at this second.
    func record(_ tune: Tune, from begin: Double) throws {
        for player in decks.map(\.player) + voices.map(\.player) { player.stop() }
        engine.stop()
        engine.reset()
        try engine.enableManualRenderingMode(.offline, format: AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!, maximumFrameCount: 4096)
        try engine.start()
        (isFilm, self.tune) = (true, tune)
        let deck = decks[0], file = files[tune]!, start = AVAudioFramePosition(begin * file.processingFormat.sampleRate)
        (deck.volume, deck.target) = (0.62, 1)
        deck.player.volume = deck.volume
        deck.player.scheduleSegment(file, startingFrame: start, frameCount: AVAudioFrameCount(file.length - start), at: nil, completionHandler: nil)
        try deck.player.playAudio()
    }

    func take(_ seconds: Double) throws -> AVAudioPCMBuffer {
        let length = AVAudioFrameCount((seconds * engine.manualRenderingFormat.sampleRate).rounded()), buffer = AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: length)!
        guard try engine.renderOffline(length, to: buffer) == .success else { throw CocoaError(.featureUnsupported) }
        return buffer
    }
    #endif
}
