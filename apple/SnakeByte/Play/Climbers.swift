import Foundation
import Observation
import SnakeByteArt
import SnakeByteKit

/// Two games for one, beside each other: each climbs at the own pace, with the original's rules, lives and points. It goes on until
/// both are out of lives, and the higher score wins.
@MainActor @Observable final class Climbers: Match {
    private(set) var numbers = [Play.Numbers(), Play.Numbers()]
    /// Out of lives
    private(set) var areOut = [false, false]
    private var areDark = [false, false]
    /// Where each of them can be seen. The rules are in the next maze while the snake is still on the stairs.
    private var mazes: [Int]

    @ObservationIgnored private var climbs: [Climb]
    /// Not all of the mazes are open, and behind the last one it goes back to the first one.
    @ObservationIgnored private let isRound: Bool
    /// For those who are on the roof
    @ObservationIgnored private var endings: [Ending?] = [nil, nil]

    /// How long somebody stays on the roof who does nothing
    private static let stay: Float = 19

    /// Both have the same apples for as long as they do the same. Usually both begin in the same maze.
    init(mazes: [Int] = [1, 1], of last: Int = Maze.count, minute: Int, second: Int, stages: [Stage], sound: Sound, controls: Controls) {
        climbs = mazes.map { Climb(minute: minute, second: second, maze: $0, of: last) }
        isRound = last < Maze.count
        self.mazes = mazes
        super.init(.score, maze: mazes.max() ?? 1, stages: stages, sound: sound, controls: controls)
    }

    /// Points, and the time that they took
    func result(of player: Int) -> (score: Int, seconds: Int) { (climbs[player].game.score, Int(climbs[player].played)) }

    override func maze(of player: Int) -> Int { mazes[player] }
    override func isDark(_ player: Int) -> Bool { areDark[player] }
    override func heading(of player: Int) -> Direction { climbs[player].heading }

    override func steer(_ player: Int, _ key: Key) {
        guard isReady, !areOut[player] else { return }
        if let ending = endings[player] {
            if ending.words >= 2 { goOn(player) }
        } else {
            climbs[player].type(key)
        }
    }

    /// Both have had enough. What they have counts.
    func end() {
        for player in 0..<2 where !areOut[player] { climbs[player].end() }
    }

    // MARK: From maze to maze

    override func enter() async {
        for (player, stage) in stages.enumerated() { await stage.blocks?.build(maze: climbs[player].game.maze) }
        count()
        isReady = true
    }

    private func come(_ player: Int, climbing: Bool) {
        let game = climbs[player].game, stage = stages[player], lower = Vector(0, -World.rise, World.next)
        let climbing = climbing && game.maze > 1
        if climbing { stage.bits?.move(by: lower) } else { stage.bits?.clear() }
        stage.blocks?.show(maze: game.maze, climbing: climbing)
        stage.rig.enter(climbing: climbing)
        let next = game.mazeAbove
        Task { [blocks = stage.blocks] in await blocks?.build(maze: next) }
        sights[player] = Sight(maze: game.maze)
        areDark[player] = false
        mazes[player] = game.maze
        count()
        let isFirst = game.score == 0 && climbs[player].played == 0
        say(Play.Banner(text: "Maze \(game.maze)", below: isFirst ? .said("The higher score wins") : game.stage > 1 ? .said("Stage \(game.stage)") : nil, seconds: isFirst ? 2.2 : 1.5), to: player)
        listen()
    }

    /// The music, and the walls between them, are for whoever is further up of those who still climb.
    private func listen() {
        let games = climbs.indices.filter { !areOut[$0] }.map { climbs[$0].game }
        guard let highest = games.max(by: { ($0.stage, $0.maze) < ($1.stage, $1.maze) }) else { return }
        maze = highest.maze
        darken(false)
        sound.play(.of(maze: maze))
    }

    private func goOn(_ player: Int) {
        guard !areDark[player] else { return }
        areDark[player] = true
        // time stands still for this one until the dark is there
        after(0.3) { [self] in
            guard !areOut[player] else { return }
            Task {
                await stages[player].blocks?.build(maze: 1)
                // it may have ended while the maze was built
                guard !areOut[player] else { return }
                endings[player] = nil
                climbs[player].goOn()
            }
        }
    }

    private func finish(_ player: Int) {
        areOut[player] = true
        areDark[player] = false
        sound.play(.over)
        say(Play.Banner(text: "Game over", below: .said("Score \(String(climbs[player].game.score))"), mood: .bad), to: player)
        listen()
        guard !areOut.contains(false) else { return }
        isDecided()
        after(2.6) { [self] in
            let scores = climbs.map(\.game.score)
            winner = scores[0] == scores[1] ? nil : scores[0] > scores[1] ? 0 : 1
            beQuiet()
            sound.play(.perfect)
            sound.play(.title)
            isOver()
        }
    }

    // MARK: Every picture

    override func frame(_ time: Double) {
        super.frame(time)
        guard isReady else { return }
        for player in 0..<2 {
            #if DEBUG
            if steered.contains(player) { pilot?.steer(&climbs[player], player) }
            #endif
            climbs[player].frame(now: clock)
            for news in climbs[player].takeNews() { hear(news, of: player) }
            let climb = climbs[player]
            if isRound, climb.phase == .leaving, climb.game.isBetweenMazes, climb.game.maze == 1, !areDark[player] { areDark[player] = true }
        }
        count()
        if winner != nil { celebrate() }
        for player in 0..<2 { draw(player, Float(min(time, 0.1))) }
    }

    private func count() {
        for player in 0..<2 {
            var now = Play.Numbers(climbs[player])
            if endings[player] != nil { now.maze = Maze.count }
            if now != numbers[player] { numbers[player] = now }
        }
    }

    private func hear(_ news: Climb.News, of player: Int) {
        let stage = stages[player], climb = climbs[player]
        switch news {
        case .entered(let climbing): come(player, climbing: climbing)
        case .swallowed(let cell, let points): swallow(player, cell, 10 - climb.game.apples, points: points, on: stage)
        case .appleCame: break
        case .tooLate:
            sound.play(.late)
            controls.rumble(0.4, sharp: 0.4, seconds: 0.22, pad: pad(player))
            say(Play.Banner(text: "Too late", below: .said("Three more apples"), mood: .special, seconds: 1.3), to: player)
        case .hurry: sound.play(.tick, volume: 0.6)
        case .gateOpened: openGate(for: player)
        case .crashed:
            crash(player, climb.trail, on: stage)
            if climb.game.lives > 1 { after(0.34) { [self] in areDark[player] = !areOut[player] } }
        case .perfect(let points):
            sound.play(.perfect)
            say(Play.Banner(text: "Perfect", below: .asItIs("+\(points)"), mood: .special, seconds: 1.6), to: player)
        case .climbing: sound.play(.climb)
        case .onTheRoof:
            endings[player] = Ending(on: stage)
            sights[player] = Sight(place: .roof)
        case .over: finish(player)
        }
    }

    private func draw(_ player: Int, _ time: Float) {
        let stage = stages[player]
        if endings[player] != nil {
            // whoever ends the game up there stays there, but goes nowhere from there
            if endings[player]!.draw(&sights[player], on: stage, for: time), !areOut[player] {
                sound.play(.perfect)
                controls.rumble(0.5, sharp: 0.5, seconds: 0.3, pad: pad(player))
                let next = min(4, climbs[player].game.stage + 1)
                say(Play.Banner(text: "Congratulations", below: .said("Go on to stage \(next)"), mood: .special), to: player)
            }
            if endings[player]!.roof.age > Self.stay, !areOut[player] { goOn(player) }
        } else if climbs[player].phase != .onTheRoof {
            sights[player].follow(climbs[player], exitIsOpen: climbs[player].exitIsOpen, for: time)
            stage.follow(climbs[player], sights[player], seconds: Float(clock.truncatingRemainder(dividingBy: 1000)), for: time)
        }
        stage.bits?.draw(for: time)
        stage.pops(time)
        stage.blocks?.draw(sights[player], for: time)
    }
}
