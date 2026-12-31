/// Two players against each other, maze after maze, until one of them has won three.
public struct Duel: Sendable {
    public enum Mode: String, CaseIterable, Sendable {
        /// Both in the same maze. They want the same apples, and can block each other.
        case together
        /// Each in a maze of their own, with the apples in the same places. Whoever is out first has won it.
        case apart
    }

    public static let winsNeeded = 3

    public let mode: Mode
    public private(set) var maze: Int
    /// Mazes that each of them has won, and apples eaten in all of those that are done
    public private(set) var won = [0, 0], eaten = [0, 0]
    /// One maze with both, or two with one of them each
    public private(set) var arenas: [Arena] = []
    /// How many mazes there were before this one
    public private(set) var round = 0
    /// Who has won this maze. Nobody has when both went out in the same moment.
    public private(set) var roundWinner: Int?

    private let mazes: ClosedRange<Int>
    private let seed: UInt64

    /// After the last of the mazes that they can play, they begin with the first one again.
    public init(_ mode: Mode, maze: Int = 1, of mazes: ClosedRange<Int> = 1...Maze.count, seed: UInt64) {
        self.mode = mode
        self.maze = min(max(maze, mazes.lowerBound), mazes.upperBound)
        self.mazes = mazes
        self.seed = seed
        build()
    }

    private mutating func build() {
        let seed = seed &+ UInt64(round) &* 7919
        roundWinner = nil
        switch mode {
        case .together:
            // whoever came from below comes from above the next time
            arenas = [Arena(maze: maze, doors: round % 2 == 0 ? [.below, .above] : [.above, .below], goal: .apples, seed: seed)]
        case .apart:
            arenas = (0..<2).map { _ in Arena(maze: maze, doors: [.below], goal: .gate, seed: seed) }
        }
    }

    /// Where this player's snake is
    public func place(of player: Int) -> (arena: Int, snake: Int) { mode == .together ? (0, player) : (player, 0) }

    public func snake(of player: Int) -> Arena.Snake {
        let place = place(of: player)
        return arenas[place.arena].snakes[place.snake]
    }

    public mutating func steer(_ player: Int, _ direction: Direction) {
        let place = place(of: player)
        arenas[place.arena].steer(place.snake, direction)
    }

    public func heading(of player: Int) -> Direction {
        let place = place(of: player)
        return arenas[place.arena].heading(place.snake)
    }

    public var isDecided: Bool { arenas.contains(where: \.isOver) }
    /// Who has won all of it
    public var winner: Int? { won.firstIndex { $0 >= Duel.winsNeeded } }

    /// The next picture, so many seconds after the last one. A pause is a time without pictures.
    public mutating func frame(_ time: Double) {
        let wasDecided = isDecided
        for i in arenas.indices { arenas[i].frame(time) }
        guard isDecided, !wasDecided else { return }
        for i in arenas.indices { arenas[i].finish() }
        switch mode {
        case .together: roundWinner = arenas[0].winner
        case .apart:
            // both can come out between two pictures
            let out = arenas.map { $0.snakes[0].out ?? .infinity }
            roundWinner = out[0] == out[1] ? nil : out[0] < out[1] ? 0 : 1
        }
        if let roundWinner { won[roundWinner] += 1 }
        for player in 0..<2 { eaten[player] += snake(of: player).eaten }
    }

    /// What happened, and in which of the mazes
    public mutating func takeNews() -> [(arena: Int, news: Arena.News)] {
        arenas.indices.flatMap { i in arenas[i].takeNews().map { (i, $0) } }
    }

    /// The one after this
    public var nextMaze: Int { maze < mazes.upperBound ? maze + 1 : mazes.lowerBound }

    public mutating func goOn() {
        guard isDecided, winner == nil else { return }
        maze = nextMaze
        round += 1
        build()
    }
}
