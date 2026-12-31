import Foundation
import Observation
import SnakeByteArt
import SnakeByteKit
import simd

/// Two race for the same ten apples, or through the same maze, until one of them has won three. `Duel` has the rules. No high score
/// and no saved climb comes out of it.
@MainActor @Observable final class Race: Match {
    /// What the signs say about one of the players
    struct Side: Equatable {
        /// Apples of this maze, and mazes
        var eaten = 0, won = 0
        /// Apples until it is decided, or until the gate opens
        var left = 10, extra = 0
        /// How much of the time for this apple is left, from 0 to 1
        var time = 1.0
        var gateIsOpen = false
    }

    private(set) var sides = [Side(), Side()]

    @ObservationIgnored private var duel: Duel

    init(_ mode: Duel.Mode, maze: Int, of mazes: ClosedRange<Int>, seed: UInt64, stages: [Stage], sound: Sound, controls: Controls) {
        duel = Duel(mode, maze: maze, of: mazes, seed: seed)
        super.init(mode == .together ? .together : .apart, maze: duel.maze, stages: stages, sound: sound, controls: controls)
    }

    override func steer(_ player: Int, _ direction: Direction) {
        if isReady { duel.steer(player, direction) }
    }

    override func heading(of player: Int) -> Direction { duel.heading(of: player) }

    // MARK: From maze to maze

    /// The first maze, and each one after it
    override func enter() async {
        isReady = false
        let maze = duel.maze
        for stage in stages { await stage.blocks?.build(maze: maze) }
        // the title may stand there by now
        guard isCurrent() else { return }
        for stage in stages {
            stage.bits?.clear()
            stage.blocks?.show(maze: maze, climbing: false)
            stage.rig.enter(climbing: false)
        }
        sights = (0..<2).map { _ in Sight(maze: maze) }
        // the gate at the top is only open for a snake that comes in there
        for i in sights.indices { sights[i].exit = mode == .together ? 0 : 1 }
        self.maze = maze
        count()
        isReady = true
        darken(false)
        sound.play(.of(maze: maze))
        let goal: LocalizedStringResource = mode == .together ? "Most of the ten apples wins" : "First one out at the top wins"
        say(Play.Banner(text: "Maze \(maze)", below: duel.round == 0 ? .said(goal) : .asItIs(result), seconds: duel.round == 0 ? 2.2 : 1.6))
        let next = duel.nextMaze
        for stage in stages { Task { await stage.blocks?.build(maze: next) } }
    }

    private var result: String { "\(duel.won[0]) : \(duel.won[1])" }

    private func decide() {
        let text: LocalizedStringResource = switch duel.roundWinner {
        case 0: "Green wins the maze"
        case 1: "Blue wins the maze"
        default: "Both at once"
        }
        winner = duel.winner
        beQuiet()
        sound.play(duel.roundWinner == nil ? .late : .perfect)
        for player in 0..<2 where player == duel.roundWinner { controls.rumble(0.7, sharp: 0.4, seconds: 0.4, pad: pad(player)) }
        guard winner == nil else {
            say(Play.Banner(text: text, below: .asItIs(result), mood: .special))
            return after(2.4) { [self] in
                beQuiet()
                sound.play(.moonlight)
                isOver()
            }
        }
        say(Play.Banner(text: text, below: duel.roundWinner == nil ? .said("Nobody wins this maze") : .asItIs(result), mood: .special))
        after(2.6) { [self] in darken(true) }
        after(2.95) { [self] in
            beQuiet()
            duel.goOn()
            Task { await enter() }
        }
    }

    // MARK: Every picture

    override func frame(_ time: Double) {
        super.frame(time)
        guard isReady else { return }
        #if DEBUG
        // side by side, two that think alike would do the same
        pilot?.steer(&duel, for: mode == .apart && duel.arenas[1].seconds < 3.2 ? [0] : steered)
        #endif
        let wasDecided = duel.isDecided
        duel.frame(time)
        for (arena, news) in duel.takeNews() { hear(news, in: arena) }
        count()
        if duel.isDecided && !wasDecided { decide() }
        if winner != nil { celebrate() }
        draw(Float(min(time, 0.1)))
    }

    private func count() {
        for player in 0..<2 {
            let place = duel.place(of: player), arena = duel.arenas[place.arena]
            let now = Side(
                eaten: arena.snakes[place.snake].eaten, won: duel.won[player], left: arena.left, extra: arena.extra, time: arena.time, gateIsOpen: arena.gateIsOpen)
            if now != sides[player] { sides[player] = now }
        }
    }

    /// Whose snake it is
    private func player(_ snake: Int, in arena: Int) -> Int { mode == .together ? snake : arena }

    private func hear(_ news: Arena.News, in arena: Int) {
        let stage = stages[arena], own = mode == .apart ? arena : nil
        switch news {
        case .swallowed(let snake, let cell):
            let player = player(snake, in: arena)
            swallow(player, cell, duel.snake(of: player).eaten, points: 1, on: stage)
        case .tooLate:
            sound.play(.late)
            if let own { say(Play.Banner(text: "Too late", below: .said("Three more apples"), mood: .special, seconds: 1.3), to: own) }
        case .hurry: sound.play(.tick, volume: 0.6)
        case .gateOpened: openGate(for: own)
        case .crashed(let snake):
            let player = player(snake, in: arena), place = crash(player, duel.snake(of: player).trail, on: stage)
            if mode == .together && sides[player].eaten > duel.snake(of: player).eaten { stage.pop("-1", at: place) }
        case .cameBack: break
        case .nextDecides:
            sound.play(.gate)
            say(Play.Banner(text: "The next apple wins", mood: .special, seconds: 1.8))
        case .over: break
        }
    }

    private func draw(_ time: Float) {
        for player in 0..<2 {
            let snake = duel.snake(of: player), arena = duel.arenas[duel.place(of: player).arena], trail = snake.trail
            sights[player].flash.go(to: 0, by: 3.2 * time)
            sights[player].crash.go(to: 0, by: 1.6 * time)
            sights[player].seconds = arena.seconds
            sights[player].way = trail
            sights[player].nose = trail.nose
            sights[player].end = trail.end
            sights[player].meals = snake.meals
            sights[player].first = -1
            sights[player].last = .infinity
            if snake.phase == .crashed {
                // it goes up in bits, from its tail to its nose
                sights[player].first = max(-1, mix(trail.end, trail.nose + 0.6, smooth((arena.seconds - snake.since - 0.15) / 0.5)))
            }
            if let gate = snake.gate { sights[player].last = Float(gate) + 3 }
        }
        for (i, arena) in duel.arenas.enumerated() {
            let players = arena.snakes.indices.map { player($0, in: i) }, stage = stages[i]
            /// Bars come up behind the tail, and go down for a snake that comes back.
            func isShut(_ door: Arena.Door) -> Bool {
                arena.snakes.contains { $0.door == door && (($0.phase == .crawling && $0.doorIsShut && $0.trail.end >= 0.9) || $0.phase == .leaving) }
            }
            // what there is only once is in the first one
            let one = players[0]
            sights[one].entrance.go(to: isShut(.below) ? 1 : 0, by: 4 * time)
            sights[one].exit.go(to: (mode == .together ? isShut(.above) : !arena.gateIsOpen) ? 1 : 0, by: (mode == .together ? 4 : 1.8) * time)
            sights[one].lightAbove.go(to: arena.gateIsOpen ? 1 : 0, by: 2.5 * time)
            sights[one].lightBelow = 0
            sights[one].baits = arena.apples.map { Sight.Bait(id: $0.id, at: World.middle($0.cell), age: arena.seconds - $0.born) }
            stage.rig.gate = sights[one].lightAbove

            // between both of them
            var seen = arena.snakes[0].trail.place(min(arena.snakes[0].trail.nose, sights[one].last))
            if arena.snakes.count > 1 { seen.at = (seen.at + arena.snakes[1].trail.place(arena.snakes[1].trail.nose).at) / 2 }
            stage.rig.follow(seen, looking: .zero, isWaiting: false, isLeaving: false, for: time)
            var shot = stage.rig.shot
            let crash = players.map { sights[$0].crash }.max() ?? 0, seconds = Float(clock.truncatingRemainder(dividingBy: 1000))
            // the other one still has to see where the snake goes
            let blow = Vector(sin(seconds * 71), sin(seconds * 83), 0) * crash * crash * (mode == .together ? 0.08 : 0.3)
            shot.eye += blow
            shot.target += blow
            stage.see(shot)
            stage.bits?.draw(for: time)
            stage.pops(time)
            stage.blocks?.draw(sights[one], with: players.count > 1 ? sights[players[1]] : nil, for: time)
        }
    }
}
