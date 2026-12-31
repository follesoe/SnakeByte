import Foundation
import simd

/// One maze when two play: with both snakes in it, or with one of them, while the other one is in a maze just like it.
///
/// The snakes are as quick as in `Game`, grow as much, and have as long for an apple. But a crash does not begin the maze anew:
/// the snake comes back through its door while everything else goes on. And each snake has a clock of its own, as one of them
/// can stop in front of a wall while the other one crawls on.
public struct Arena: Sendable {
    public enum Goal: Sendable {
        /// Ten apples for both of them. Whoever has eaten more of them in the end wins, and a crash costs one.
        case apples
        /// Ten apples for each, and then out through the gate.
        case gate
    }

    public enum Door: Sendable {
        case below, above

        var cell: Cell { self == .below ? Maze.entrance : Maze.exit }
        var inward: Direction { self == .below ? .up : .down }
    }

    /// The numbers are those of the snakes.
    public enum News: Equatable, Sendable {
        case swallowed(Int, Cell)
        case tooLate
        case hurry
        case gateOpened
        case crashed(Int)
        case cameBack(Int)
        /// Both have eaten as many, and the next apple decides.
        case nextDecides
        case over
    }

    public struct Snake: Sendable {
        public enum Phase: Sendable {
            /// In its door, before it sets off
            case waiting
            case crawling, crashed
            /// Out through the gate, and up the stairs
            case leaving
        }

        public let door: Door
        public fileprivate(set) var trail: Trail
        public fileprivate(set) var phase = Phase.waiting
        /// When this phase began, by the clock of the maze
        public fileprivate(set) var since: Float = 0
        /// The apples that it has. After a crash it comes back as long as that.
        public fileprivate(set) var eaten = 0
        /// Where swallowed apples are, in cells behind the nose
        public fileprivate(set) var meals: [Float] = []
        public fileprivate(set) var doorIsShut = false
        /// When it went through the gate
        public fileprivate(set) var out: Double?
        /// The number of the cell in the gate on its way
        public fileprivate(set) var gate: Int?

        fileprivate var direction: Direction
        fileprivate var growing = 0
        fileprivate var steering = Steering()
        fileprivate var began = 0.0, due: Double
        fileprivate var isHeld = false

        fileprivate init(_ door: Door, due: Double) {
            self.door = door
            self.due = due
            trail = Trail(at: door.cell, door.inward)
            direction = door.inward
            comeIn()
        }

        fileprivate mutating func comeIn(with apples: Int = 0) {
            trail = Trail(at: door.cell, door.inward)
            trail.go(nose: 1, tail: -Float(Trail.firstLength))
            trail.move(0)
            direction = door.inward
            growing = Game.cellsPerApple * (apples + 1)
            meals.removeAll()
            doorIsShut = false
        }

        /// The cell that the rules have its head in
        public var head: Cell { trail.cell(trail.head) }
        public var isAlive: Bool { phase == .waiting || phase == .crawling }
        /// All of it is up the stairs, and it goes no further.
        public var isGone: Bool { gate.map { trail.tail > $0 + 5 } ?? false }
    }

    public struct Apple: Identifiable, Equatable, Sendable {
        public let id: Int
        public let cell: Cell
        /// When it came, on the clock of `seconds`
        public let born: Float
        /// Who has eaten it, and where on its way the nose reaches it
        fileprivate(set) var eater: Int?, place: Float = 0

        public var isEaten: Bool { eater != nil }
    }

    /// The time after a crash until the snake is back in its door, and from there until it sets off
    static let away = 0.9, pause = 0.6
    /// Rounds of the original's counting loop after each step. Both are always equally quick, and it ends before nobody can steer.
    static let slowest = 5000, quickest = 2500
    /// Two that want the same cell within this time, in seconds, both crash.
    static let atOnce = 0.02

    public let maze: Int, goal: Goal
    public private(set) var snakes: [Snake]
    public private(set) var apples: [Apple] = []
    /// Apples until this maze is decided, or until the gate opens, and those that came because time ran out
    public private(set) var left = Game.applesPerMaze, extra = 0
    public private(set) var gateIsOpen = false
    /// Nobody moves any more, but whoever is on the stairs.
    public private(set) var isOver = false
    /// The next apple decides.
    public private(set) var isTied = false
    public private(set) var clock = 0.0

    private var field = [Game.Content](repeating: .empty, count: (Maze.width + 2) * (Maze.height + 2))
    private var timer: Int, steps = 0
    private var news: [News] = []
    private let seed: UInt64, walls: Set<Cell>
    private var nextID = 0

    /// The snakes set off after so many seconds. Two arenas with the same seed have their apples in the same places.
    public init(maze: Int, doors: [Door], goal: Goal, seed: UInt64, wait: Double = 1.8) {
        self.maze = maze
        self.goal = goal
        self.seed = seed
        walls = Maze.walls(maze)
        timer = Game.timePerApple * doors.count
        snakes = doors.map { Snake($0, due: wait) }
        for i in field.indices { field[i] = .empty }
        for cell in walls { self[cell] = .deadly }
        for x in 0...Maze.width + 1 { (self[Cell(x, 0)], self[Cell(x, Maze.height + 1)]) = (.deadly, .deadly) }
        putApple()
    }

    public private(set) subscript(cell: Cell) -> Game.Content {
        get { field[cell.y * (Maze.width + 2) + cell.x] }
        set { field[cell.y * (Maze.width + 2) + cell.x] = newValue }
    }

    public var seconds: Float { Float(clock) }
    /// How much of the time for this apple is left, from 0 to 1
    public var time: Double { min(1, Double(timer) / Double(Game.timePerApple * snakes.count)) }

    public mutating func takeNews() -> [News] {
        defer { news.removeAll() }
        return news
    }

    // MARK: Steering

    /// What is around the head of a snake, for its steering. It never goes back.
    private struct Sense: Steered {
        let direction: Direction
        let ahead: Bool, left: Bool, right: Bool

        func crashes(after key: Key?) -> Bool {
            let way = key?.steers(direction) ?? direction
            return way == direction ? ahead : way == direction.toLeft ? left : right
        }
    }

    private func sense(_ number: Int) -> Sense {
        let head = snakes[number].head, way = snakes[number].direction
        func isDeadly(_ way: Direction) -> Bool { self[head.next(way)] == .deadly }
        return Sense(direction: way, ahead: isDeadly(way), left: isDeadly(way.toLeft), right: isDeadly(way.toRight))
    }

    public mutating func steer(_ number: Int, _ key: Key) {
        guard !isOver, snakes[number].isAlive else { return }
        snakes[number].steering.type(key, for: sense(number))
    }

    public func heading(_ number: Int) -> Direction { snakes[number].steering.heading(sense(number)) }

    /// Where the snake goes at the end of this step, as far as anyone knows now
    private func way(_ number: Int) -> Direction {
        let sense = sense(number)
        return snakes[number].steering.waits(sense) ? sense.direction : snakes[number].steering.first?.steers(sense.direction) ?? sense.direction
    }

    // MARK: Time

    /// The next picture, so many seconds after the last one
    public mutating func frame(_ time: Double) {
        clock += time
        var stopped = [Bool](repeating: false, count: snakes.count)
        while let next = snakes.indices.filter({ !stopped[$0] && snakes[$0].due <= clock && (!isOver || snakes[$0].phase == .leaving) && !snakes[$0].isGone })
            .min(by: { snakes[$0].due < snakes[$1].due }) {
            if snakes[next].isAlive {
                let due = snakes[next].due
                if isShutIn(next) || snakes[next].steering.hesitates(sense(next), at: clock, due: due, step: due - snakes[next].began) {
                    snakes[next].isHeld = true
                    stopped[next] = true
                    continue
                }
                // the time in front of the wall is not made up for
                if snakes[next].isHeld { snakes[next].due = clock }
                snakes[next].isHeld = false
            }
            advance(next)
        }
        for i in snakes.indices {
            if snakes[i].isAlive && !isOver { snakes[i].trail.aim(way(i)) }
            // a copy of the snake would be a copy of its way
            let step = snakes[i].due - snakes[i].began, done = step > 0 ? clamp(Float((clock - snakes[i].began) / step)) : 1
            snakes[i].trail.settle(for: Float(time), step: Float(step))
            snakes[i].trail.move(snakes[i].phase == .waiting ? smooth(done) : done)
            for j in snakes[i].meals.indices { snakes[i].meals[j] += 7 * Float(time) }
            let long = snakes[i].trail.nose - snakes[i].trail.end
            snakes[i].meals.removeAll { $0 > long }
        }
        for apple in apples {
            guard let eater = apple.eater, snakes[eater].trail.nose >= apple.place + 0.12 else { continue }
            snakes[eater].meals.append(0.6)
            news.append(.swallowed(eater, apple.cell))
            apples.removeAll { $0.id == apple.id }
        }
    }

    /// Somebody lies in front of the door.
    private func isShutIn(_ i: Int) -> Bool {
        guard snakes[i].phase == .waiting else { return false }
        let first = snakes[i].head.next(snakes[i].door.inward)
        return [first, first.next(snakes[i].door.inward)].contains { self[$0] == .deadly && !walls.contains($0) }
    }

    private mutating func advance(_ i: Int) {
        snakes[i].began = snakes[i].due
        switch snakes[i].phase {
        case .waiting, .crawling: step(i)
        case .crashed: comeBack(i)
        case .leaving: climb(i)
        }
    }

    /// As long as a step of the original with so many rounds of its counting loop, and with what else it did
    private var stepTime: Double {
        let rounds = max(Arena.quickest, Arena.slowest - 3 * (steps / snakes.count))
        return Double(5562 + rounds * 18 + rounds >> 1) * 1e-6 / Pace.of(maze: maze)
    }

    private mutating func enter(_ phase: Snake.Phase, _ i: Int) {
        snakes[i].phase = phase
        snakes[i].since = seconds
    }

    // MARK: The snakes

    private mutating func step(_ i: Int) {
        let sense = sense(i), direction = way(i), long = stepTime
        if snakes[i].steering.waits(sense) { snakes[i].steering.waitLonger(sense) } else { _ = snakes[i].steering.take() }
        snakes[i].direction = direction
        let from = snakes[i].head, to = from.next(direction)
        steps += 1

        // two that meet in a cell, or nose to nose, both crash, whoever was there a moment earlier. One that waits in its door goes
        // nowhere, and can't help it.
        for j in snakes.indices where j != i && snakes[j].phase == .crawling {
            let other = snakes[j].head, next = other.next(way(j))
            if (next == to && self[to] != .deadly && snakes[j].due - snakes[i].due < Arena.atOnce) || (to == other && next == from) {
                crash(i)
                return crash(j)
            }
        }
        switch self[to] {
        case .deadly: return crash(i)
        case .exit: leave(i)
        case .apple: eat(i, to)
        case .empty: runOut()
        }
        self[to] = .deadly
        if snakes[i].phase == .waiting { enter(.crawling, i) }
        snakes[i].trail.advance(direction)
        moveTail(i)
        snakes[i].due += long
        go(i)
    }

    private mutating func go(_ i: Int) {
        let head = snakes[i].trail.head, tail = snakes[i].trail.tail
        snakes[i].trail.aim(snakes[i].trail[head].to)
        snakes[i].trail.go(nose: Float(head + 1), tail: Float(min(tail, head - Trail.firstLength)))
    }

    private mutating func moveTail(_ i: Int) {
        guard snakes[i].growing == 0 else { return snakes[i].growing -= 1 }
        clear(snakes[i].trail.cell(snakes[i].trail.tail), of: i)
        snakes[i].trail.tail += 1
    }

    /// The doors stay shut behind them.
    private mutating func clear(_ cell: Cell, of i: Int) {
        if cell == snakes[i].door.cell { snakes[i].doorIsShut = true } else if 2..<Maze.height ~= cell.y { self[cell] = .empty }
    }

    private mutating func crash(_ i: Int) {
        // what one still sees of it is in nobody's way
        let shut = snakes[i].doorIsShut
        for number in snakes[i].trail.tail...snakes[i].trail.head { clear(snakes[i].trail.cell(number), of: i) }
        snakes[i].doorIsShut = shut
        snakes[i].trail.stay()
        snakes[i].steering.clear()
        if goal == .apples { snakes[i].eaten = max(0, snakes[i].eaten - 1) }
        snakes[i].due += Arena.away
        enter(.crashed, i)
        news.append(.crashed(i))
    }

    private mutating func comeBack(_ i: Int) {
        for apple in apples where apple.eater == i { apples.removeAll { $0.id == apple.id } }
        // those that came because it was late have not made it longer for good
        snakes[i].comeIn(with: goal == .apples ? snakes[i].eaten : Game.applesPerMaze - left)
        snakes[i].due += Arena.pause
        enter(.waiting, i)
        news.append(.cameBack(i))
    }

    private mutating func leave(_ i: Int) {
        snakes[i].out = snakes[i].due
        snakes[i].gate = snakes[i].trail.head + 1
        enter(.leaving, i)
        finish()
    }

    /// Straight up the stairs, where there are no rules
    private mutating func climb(_ i: Int) {
        snakes[i].trail.climb()
        moveTail(i)
        snakes[i].due += stepTime / Climb.hurry(after: snakes[i].trail.head - (snakes[i].gate ?? snakes[i].trail.head))
        go(i)
    }

    /// It is decided, here or in the other maze.
    public mutating func finish() {
        guard !isOver else { return }
        isOver = true
        news.append(.over)
    }

    // MARK: Apples

    private mutating func eat(_ i: Int, _ cell: Cell) {
        snakes[i].growing += Game.cellsPerApple
        snakes[i].eaten += 1
        timer = Game.timePerApple * snakes.count
        if let apple = apples.firstIndex(where: { $0.cell == cell && !$0.isEaten }) {
            apples[apple].eater = i
            apples[apple].place = Float(snakes[i].trail.head + 1)
        }
        guard goal == .apples else {
            if extra > 0 { return extra -= 1 }
            left -= 1
            guard left == 0 else { return putApple() }
            gateIsOpen = true
            self[Maze.exit] = .exit
            return news.append(.gateOpened)
        }
        left -= 1
        if left == 0 {
            guard winner == nil else { return finish() }
            left = 1
            isTied = true
            news.append(.nextDecides)
        }
        if !apples.contains(where: { !$0.isEaten }) { putApple() }
    }

    /// Who has more apples, if there are two
    public var winner: Int? {
        let eaten = snakes.map(\.eaten)
        return eaten.count < 2 || eaten[0] == eaten[1] ? nil : eaten[0] > eaten[1] ? 0 : 1
    }

    /// A step without an apple. After too many of them more apples come. In a maze of one's own they have to be eaten as well, but
    /// then they do not become more and more: whoever is late once should still get out.
    private mutating func runOut() {
        guard !gateIsOpen else { return }
        timer -= 1
        if timer <= 20 * snakes.count && timer % (4 * snakes.count) == 0 && timer > 0 { news.append(.hurry) }
        guard timer <= 0 else { return }
        timer = Game.timePerApple * snakes.count
        let more = goal == .gate ? (extra > 0 ? 0 : Game.extraApples) : min(Game.extraApples, left - apples.count { !$0.isEaten })
        guard more > 0 else { return }
        for _ in 0..<more { putApple() }
        if goal == .gate { extra += more }
        news.append(.tooLate)
    }

    private mutating func putApple() {
        var dice = Dice(seed: seed &+ UInt64(nextID) &* 0x9e37_79b9_7f4a_7c15)
        // two who want the same apple should both have about as far to it
        let far = snakes.count > 1 ? snakes.map { distances(from: $0.isAlive ? $0.head : $0.door.cell) } : []
        var best: (cell: Cell, uneven: Int)?, found = 0
        for _ in 0..<5000 where found < (far.isEmpty ? 1 : 8) {
            let cell = Cell(.random(in: 2..<Maze.width, using: &dice), .random(in: 2..<Maze.height, using: &dice))
            guard self[cell] == .empty else { continue }
            found += 1
            let uneven = far.isEmpty ? 0 : abs(min(far[0][cell], 999) - min(far[1][cell], 999))
            if best == nil || uneven < best!.uneven { best = (cell, uneven) }
        }
        guard let cell = best?.cell else { return }
        self[cell] = .apple
        nextID += 1
        apples.append(Apple(id: nextID, cell: cell, born: seconds))
    }

    /// Always the same after the same seed
    private struct Dice: RandomNumberGenerator {
        var seed: UInt64

        mutating func next() -> UInt64 {
            seed &+= 0x9e37_79b9_7f4a_7c15
            var x = seed
            x = (x ^ x >> 30) &* 0xbf58_476d_1ce4_e5b9
            x = (x ^ x >> 27) &* 0x94d0_49bb_1331_11eb
            return x ^ x >> 31
        }
    }
}
