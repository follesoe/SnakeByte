#if DEBUG
/// Steers a snake by itself, for tests and for pictures.
public struct Pilot: Sendable {
    /// It thinks once in each cell.
    private var before = [Cell?](repeating: nil, count: 2)

    public init() {}

    /// On the shortest way to an apple, or out. With no way there, to where there is the most room.
    private func way(from head: Cell, heading now: Direction, in field: some Field, to goals: [Cell], needs room: Int) -> Direction {
        let sides = [now, now.toLeft, now.toRight].filter { field[head.next($0)] != .deadly }
        if let out = sides.first(where: { field[head.next($0)] == .exit }) { return out }
        guard sides.count > 1 else { return sides.first ?? now }
        let far = goals.map { field.distances(from: $0) }
        func steps(_ side: Direction) -> Int { far.map { $0[head.next(side)] }.min() ?? .max }
        func space(_ side: Direction) -> Int { field.distances(from: head.next(side)).cells }
        let good = sides.filter { steps($0) < .max && (room == 0 || space($0) > room) }
        return good.min { steps($0) < steps($1) } ?? sides.max { space($0) < space($1) } ?? now
    }

    // With time enough it keeps out of corners that are too small for it.

    public func way(for number: Int, in arena: Arena) -> Direction {
        let snake = arena.snakes[number], isBold = arena.gateIsOpen || arena.time < 0.5
        return way(
            from: snake.head, heading: arena.heading(number), in: arena, to: arena.gateIsOpen ? [Maze.exit] : arena.apples.filter { !$0.isEaten }.map(\.cell),
            needs: isBold ? 0 : snake.eaten * Game.cellsPerApple)
    }

    public mutating func steer(_ duel: inout Duel, for players: [Int] = [0, 1]) {
        for player in players {
            let place = duel.place(of: player), arena = duel.arenas[place.arena]
            guard arena.snakes[place.snake].isAlive, !arena.isOver, arena.snakes[place.snake].head != before[player] else { continue }
            before[player] = arena.snakes[place.snake].head
            let way = way(for: place.snake, in: arena)
            if way != arena.heading(place.snake) { duel.steer(player, Key(way)) }
        }
    }

    /// The same for a climb, of which it can steer two
    public mutating func steer(_ climb: inout Climb, _ number: Int = 0) {
        let game = climb.game
        guard climb.phase == .playing, !game.dead, !game.mazeOver, game.head != before[number] else { return }
        before[number] = game.head
        let isBold = climb.exitIsOpen || game.timer < Game.timePerApple / 2
        let way = way(
            from: game.head, heading: climb.heading, in: game, to: climb.exitIsOpen ? [Maze.exit] : climb.apples.filter { !$0.isEaten }.map(\.cell),
            needs: isBold ? 0 : (Game.applesPerMaze - game.apples) * Game.cellsPerApple)
        if way != climb.heading { climb.type(Key(way)) }
    }
}
#endif
