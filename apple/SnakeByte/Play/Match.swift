import Foundation
import Observation
import SnakeByteArt
import SnakeByteKit

/// A game for two, from its first maze until it is left. This is what all of them have: the clock, the words, and what one hears
/// and feels. `Race` and `Climbers` know how it is played.
@MainActor @Observable class Match {
    enum Mode: String, CaseIterable {
        /// A race in the same maze, or in two that are alike
        case together, apart
        /// Each climbs alone, for the most points.
        case score

        /// Each of them has a half of the screen.
        var hasHalves: Bool { self != .together }
    }

    static let colours: [LocalizedStringResource] = ["Green", "Blue"]

    /// What they are called on the list of the high scores until they write their names
    static func names() -> [String] { colours.map { String(localized: $0) } }

    let mode: Mode
    /// For the next one
    @ObservationIgnored let first: Int
    /// What the walls between both of them look like, and the music
    var maze: Int
    /// For both of them
    private(set) var banner: Play.Banner?
    /// Only for one of them
    private(set) var ownBanners: [Play.Banner?] = [nil, nil]
    /// Who has won all of it, if somebody has
    var winner: Int?

    /// Dark, or light again
    @ObservationIgnored var darken: (Bool) -> Void = { _ in }
    @ObservationIgnored var isOver: () -> Void = {}
    /// Nothing changes any more, but it can still be seen for a moment.
    @ObservationIgnored var isDecided: () -> Void = {}
    /// It has not been left yet.
    @ObservationIgnored var isCurrent: () -> Bool = { true }
    /// Which controller shakes for this player
    @ObservationIgnored var pad: (Int) -> Int? = { _ in nil }

    /// One for each maze that there is at the same time
    @ObservationIgnored let stages: [Stage]
    @ObservationIgnored let sound: Sound
    @ObservationIgnored let controls: Controls
    @ObservationIgnored var sights = [Sight(), Sight()]
    @ObservationIgnored private(set) var clock = 0.0
    /// The mazes are there, and the snakes can come.
    @ObservationIgnored var isReady = false
    /// Things that happen a little later, unless there is a pause
    @ObservationIgnored private var later: [(at: Double, what: () -> Void)] = []
    @ObservationIgnored private var numberOfBanners = 0
    @ObservationIgnored private var nextParty = 0.0
    #if DEBUG
    /// It plays by itself.
    @ObservationIgnored var pilot: Pilot?
    /// Those who do not wait for a player
    @ObservationIgnored var steered = [0, 1]
    #endif

    init(_ mode: Mode, maze: Int, stages: [Stage], sound: Sound, controls: Controls) {
        self.mode = mode
        self.maze = maze
        first = maze
        self.stages = stages
        self.sound = sound
        self.controls = controls
    }

    // MARK: What each of them does in its own way

    func steer(_ player: Int, _ direction: Direction) {}
    /// Where the snake of this player goes
    func heading(of player: Int) -> Direction { .up }
    /// The first maze
    func enter() async {}
    /// The maze of this player
    func maze(of player: Int) -> Int { maze }
    /// Nothing can be seen of this half for a moment.
    func isDark(_ player: Int) -> Bool { false }

    /// The next picture. In a pause there is no time.
    func frame(_ time: Double) {
        clock += time
        let due = later.filter { $0.at <= clock }
        later.removeAll { $0.at <= clock }
        for next in due { next.what() }
    }

    // MARK: Words

    /// What this player can read
    func banner(for player: Int) -> Play.Banner? { ownBanners[player] ?? banner }

    func after(_ seconds: Double, _ what: @escaping () -> Void) { later.append((clock + seconds, what)) }

    func say(_ banner: Play.Banner, to player: Int? = nil) {
        numberOfBanners += 1
        var banner = banner
        let number = numberOfBanners
        banner.id = number
        if let player { ownBanners[player] = banner } else { self.banner = banner }
        guard let seconds = banner.seconds else { return }
        after(seconds) { [self] in
            if self.banner?.id == number { self.banner = nil }
            for i in ownBanners.indices where ownBanners[i]?.id == number { ownBanners[i] = nil }
        }
    }

    func beQuiet() {
        banner = nil
        ownBanners = [nil, nil]
    }

    // MARK: What happens to a snake

    /// It has swallowed this apple, the first one or the tenth.
    func swallow(_ player: Int, _ cell: Cell, _ number: Int, points: Int, on stage: Stage) {
        let place = World.middle(cell) + Vector(0, 0.45, 0)
        sights[player].flash = 1
        sound.play(.bite, speed: 1 + 0.05 * Float(min(10, number)))
        controls.rumble(0.55, sharp: 0.7, seconds: 0.05, pad: pad(player))
        stage.bits?.throwing(.red, 14, from: place, speed: 3.4, size: 0.13)
        stage.bits?.throwing(player == 0 ? .green : .blue, 6, from: place, speed: 2.8, size: 0.11)
        stage.pop("+\(points)", at: place)
    }

    /// Returns where that was.
    @discardableResult func crash(_ player: Int, _ trail: Trail, on stage: Stage) -> Vector {
        let place = trail.place(trail.nose).at + Vector(0, 0.3, 0)
        sights[player].crash = 1
        sound.play(.crash)
        controls.rumble(1, sharp: 0.6, seconds: 0.38, pad: pad(player))
        stage.bits?.throwing(.gold, 16, from: place, speed: 5, size: 0.12)
        stage.bits?.throwing(player == 0 ? .green : .blue, 20, from: place, speed: 4.4, size: 0.15)
        return place
    }

    func openGate(for player: Int?) {
        sound.play(.gate)
        controls.rumble(0.6, sharp: 0.2, seconds: 0.45, pad: player.flatMap(pad))
        say(Play.Banner(text: "The gate is open", seconds: 1.6), to: player)
    }

    /// Bits in the colour of the winner, all over the maze
    func celebrate() {
        guard let winner, clock >= nextParty else { return }
        nextParty = clock + .random(in: 0.25...0.6)
        let place = Vector(.random(in: -13...13), 0.3, .random(in: -10...10))
        for kind in [winner == 0 ? .green : .blue, .gold] as [Bits.Kind] { stages[mode.hasHalves ? winner : 0].bits?.throwing(kind, 12, from: place, speed: 6, size: 0.16) }
    }
}
