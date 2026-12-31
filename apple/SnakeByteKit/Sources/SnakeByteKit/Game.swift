/// What a player can type. The numbers are the characters that the original listens to.
public enum Key: Int, Codable, Sendable {
    case up = 105, left = 106, down = 109, right = 107
    case turnLeft = 49, turnRight = 51
    case pause = 13
    case endGame = 5
    case nextStage = 9
    case nextMaze = 17
    /// Does nothing, but any key ends a pause.
    case space = 32

    public init(_ direction: Direction) {
        switch direction {
        case .up: self = .up
        case .left: self = .left
        case .down: self = .down
        case .right: self = .right
        }
    }

    var direction: Direction? {
        switch self {
        case .up: .up
        case .left: .left
        case .down: .down
        case .right: .right
        default: nil
        }
    }

    /// It is there for steering, and nothing else.
    var steers: Bool { direction != nil || self == .turnLeft || self == .turnRight }

    /// Where a snake goes after this key. It can't turn around on the spot.
    public func steers(_ now: Direction) -> Direction {
        switch self {
        case .turnLeft: now.toLeft
        case .turnRight: now.toRight
        default: direction.flatMap { $0.opposite == now ? nil : $0 } ?? now
        }
    }
}

/// The rules of Snake-Byte.
///
/// They are a translation of the program from 1983, procedure by procedure, and know nothing about pictures, sounds or
/// clocks. `advance` plays until the original would have made a pause, and says how long that was. What happened until then is
/// in `events`. The tests play recorded games of the original and compare every pause.
public struct Game: Codable, Sendable {
    public enum Content: UInt8, Codable, Sendable {
        case deadly, apple, empty, exit
    }

    public enum Event: Equatable, Sendable {
        // what the original draws
        case cleared
        case brick(Int, Cell)
        case floor(Cell)
        case apple(Cell)
        case body(from: Direction, to: Direction, Cell)
        case head(Direction, Cell)
        case tail(Direction, Cell)
        case time(Int)
        // and what it means
        case entered
        case ate(Cell, points: Int)
        case tooLate
        case gateOpened
        case entranceShut
        case crashed
        /// The snake is on its way out. The points are for a maze without a mistake.
        case left(perfect: Int?)
    }

    public enum Moment: Equatable, Sendable {
        /// The original counts to `rounds` now. With everything it did before, it takes so many microseconds until it goes on.
        case pause(rounds: Int, microseconds: Int)
        /// Nothing goes on before there is a key.
        case waiting
        case over
    }

    public static let lastStage = 4
    static let timePerApple = 70, cellsPerApple = 6, applesPerMaze = 10, extraApples = 3
    static let longPause = 30000
    static let gatePost = 10, frameBrick = 5

    public private(set) var head = Maze.entrance, tail = Maze.entrance
    public private(set) var direction = Direction.up, tailDirection = Direction.up
    /// Apples left of the ten, and those that came because time ran out.
    public private(set) var apples = 0, extra = 0
    public private(set) var maze = 1, stage = 1, lives = 3, score = 0
    /// After this one comes the first maze again, at the next stage. The original has all thirty.
    var top = Maze.count
    /// Steps for which the tail stays where it is.
    public private(set) var growing = 0
    /// Steps until more apples come.
    public private(set) var timer = 0
    /// Rounds of the original's counting loop after each step, now and at the start of a maze.
    public private(set) var delay = 0, firstDelay = 0
    public private(set) var allEaten = false, mazeOver = false, dead = false, gameOver = false, flawless = true
    public private(set) var seed: UInt32
    public private(set) var events: [Event] = []

    private var field = [Content](repeating: .empty, count: Game.cells)
    /// The direction in which the snake left a cell.
    private var way = [Direction](repeating: .up, count: Game.cells)
    private var work = 0
    private var next = Phase.entering

    private enum Phase: String, Codable {
        case entering, stepping, paused, leaving, crawling, finished, over
    }

    /// All but the events, which are only for whoever called `advance`.
    private enum CodingKeys: String, CodingKey {
        case head, tail, direction, tailDirection, apples, extra, maze, stage, lives, score, growing, timer, delay, firstDelay
        case allEaten, mazeOver, dead, gameOver, flawless, seed, field, way, work, next
    }

    /// A game that comes from a file can be anything.
    var isSound: Bool {
        let inside = { (cell: Cell) in 1...Maze.width ~= cell.x && 0...Maze.height + 1 ~= cell.y }
        return field.count == Game.cells && way.count == Game.cells && inside(head) && inside(tail) && 1...Maze.count ~= maze
            && 1...Game.lastStage ~= stage && 0...30_000 ~= delay && 0...30_000 ~= firstDelay && lives >= 0 && 0..<1_000_000 ~= score && seed < 1 << 20
    }

    /// The original takes the minute and the second when it is started, and puts the apples by them.
    public init(minute: Int, second: Int) {
        // It meant to add 1000, but it forgot to turn the digits from characters into numbers.
        seed = UInt32(54328 + 100 * minute + second)
        start()
    }

    /// Starts all over. A game begins with the first maze, and a test with any.
    public mutating func start(maze: Int = 1) {
        score = 0
        self.maze = maze
        stage = 1
        firstDelay = 5000
        lives = 3
        flawless = true
        gameOver = false
        next = .entering
    }

    /// The next step with this key ends in a wall, or in the snake itself.
    public func crashes(after key: Key? = nil) -> Bool {
        next == .stepping && self[head.next(key?.steers(direction) ?? direction)] == .deadly
    }

    /// Up the stairs from this maze. Above all thirty there is the roof, as if it was one more.
    public var mazeAbove: Int { maze < top || top == Maze.count ? maze + 1 : 1 }

    /// The next thing that happens is a new maze.
    public var isBetweenMazes: Bool { next == .entering }

    public subscript(cell: Cell) -> Content {
        field[Game.index(cell)]
    }

    /// Goes on until the next pause. The keys are asked for one at a time.
    public mutating func advance(nextKey: () -> Key?) -> Moment {
        events.removeAll(keepingCapacity: true)
        work = 0
        switch next {
        case .entering:
            enterMaze(nextKey)
            next = .stepping
            return pause(Game.longPause)
        case .stepping:
            let key = nextKey()
            if key == .pause {
                while nextKey() != nil {}
                next = .paused
                return .waiting
            }
            return step(key)
        case .paused:
            guard nextKey() != nil else { return .waiting }
            return step(nil)
        case .leaving:
            return leave()
        case .crawling:
            return crawl()
        case .finished:
            put(brick: Game.frameBrick, Cell(Maze.door - 1, 1))
            put(brick: Game.frameBrick, Maze.exit)
            put(brick: Game.frameBrick, Cell(Maze.door + 1, 1))
            lives += 1
            flawless = true
            nextMaze()
            next = gameOver ? .over : .entering
            return pause(Game.longPause)
        case .over:
            return .over
        }
    }

    // MARK: Time

    // The counting loop took the 8086 91 clocks a round, and a little more when the screen was using the memory: 18.5
    // microseconds. `work` is what else the original was busy with, in microseconds on the emulated Apricot.
    private func pause(_ rounds: Int) -> Moment {
        .pause(rounds: rounds, microseconds: work + 62 + rounds * 18 + rounds >> 1)
    }

    // MARK: The field

    private static let cells = (Maze.width + 2) * (Maze.height + 2)

    private static func index(_ cell: Cell) -> Int {
        cell.y * (Maze.width + 2) + cell.x
    }

    private mutating func put(_ content: Content, _ cell: Cell, _ event: Event) {
        field[Game.index(cell)] = content
        events.append(event)
    }

    private mutating func put(brick: Int, _ cell: Cell) {
        put(.deadly, cell, .brick(brick, cell))
    }

    private mutating func putFloor(_ cell: Cell) {
        put(.empty, cell, .floor(cell))
    }

    private mutating func openDoor(_ door: Cell) {
        put(brick: Game.gatePost, Cell(door.x - 1, door.y))
        put(brick: Game.gatePost, Cell(door.x + 1, door.y))
        putFloor(door)
        field[Game.index(door)] = .exit
    }

    private mutating func chance(_ n: Int) -> Int {
        seed = (seed * 9749) & 0x1ffff
        return Int((seed * UInt32(n)) >> 17) + 1
    }

    private mutating func putApple() {
        var cell: Cell
        repeat {
            let x = chance(Maze.width - 2) + 1
            cell = Cell(x, chance(Maze.height - 2) + 1)
        } while self[cell] != .empty
        put(.apple, cell, .apple(cell))
        work += 6900
    }

    // MARK: Stages, mazes and points

    private mutating func nextStage() {
        stage = min(stage + 1, Game.lastStage)
        firstDelay -= 1000
        if firstDelay < 2000 {
            firstDelay = 2000
        } else if delay >= 2000 {
            delay -= 1000
        }
        work += 148500
    }

    private mutating func nextMaze() {
        maze += 1
        if maze > top {
            maze = 1
            nextStage()
        }
    }

    private mutating func addPoints(_ points: Int) -> Int {
        let worth = points * (stage + 1) * maze
        score += worth
        if score > 999995 { score -= 1_000_000 }
        tellScore()
        return worth
    }

    private mutating func tellScore() {
        work += 28300
    }

    private mutating func eat() {
        growing += Game.cellsPerApple
        if extra > 0 {
            extra -= 1
        } else {
            apples -= 1
            if apples == 0 {
                openDoor(Maze.exit)
                allEaten = true
                events.append(.gateOpened)
            } else {
                putApple()
            }
        }
        events.append(.ate(head, points: addPoints(5)))
    }

    // MARK: The snake

    private mutating func steer(_ key: Key?) {
        guard let key else { return }
        direction = key.steers(direction)
        switch key {
        case .endGame:
            gameOver = true
        case .nextMaze:
            mazeOver = true
            allEaten = false
            score = 0
            tellScore()
            nextMaze()
        case .nextStage:
            nextStage()
        default:
            break
        }
    }

    private mutating func moveHead(_ key: Key?) {
        let from = direction.opposite
        steer(key)
        way[Game.index(head)] = direction
        put(.deadly, head, .body(from: from, to: direction, head))
        head = head.next(direction)

        switch self[head] {
        case .deadly:
            dead = true
            events.append(.crashed)
        case .apple:
            eat()
            timer = Game.timePerApple
        case .empty:
            timer -= 1
            if timer == 0 && !allEaten {
                for _ in 0..<Game.extraApples { putApple() }
                extra += Game.extraApples
                tellScore()
                timer = Game.timePerApple
                events.append(.tooLate)
            }
        case .exit:
            mazeOver = true
        }
        put(.deadly, head, .head(direction, head))
        if !allEaten {
            events.append(.time(timer))
            work += 1950 + (timer >> 3) * 200
        }
    }

    private mutating func moveTail() {
        if growing > 0 {
            growing -= 1
            return
        }
        if tail == Maze.entrance {
            for x in Maze.door - 1...Maze.door + 1 { put(brick: Game.frameBrick, Cell(x, Maze.height)) }
            events.append(.entranceShut)
        } else {
            putFloor(tail)
        }
        tail = tail.next(tailDirection)
        tailDirection = way[Game.index(tail)]
        put(.deadly, tail, .tail(tailDirection, tail))
    }

    private mutating func step(_ key: Key?) -> Moment {
        moveHead(key)
        moveTail()
        if delay > 1000 && !allEaten { delay -= 3 }
        work += 2550
        next = mazeOver || dead || gameOver ? .leaving : .stepping
        return pause(delay)
    }

    // MARK: The way out

    private mutating func leave() -> Moment {
        if mazeOver && allEaten {
            let perfect = flawless ? addPoints(10) : nil
            events.append(.left(perfect: perfect))
            put(.deadly, Maze.exit, .body(from: .down, to: .up, Maze.exit))
            return crawl()
        }
        if dead {
            flawless = false
            lives -= 1
            if lives == 0 { gameOver = true }
        }
        next = gameOver ? .over : .entering
        return pause(Game.longPause)
    }

    /// The rest of the snake follows its head through the exit.
    private mutating func crawl() -> Moment {
        moveTail()
        work += 540
        next = tail == Maze.exit ? .finished : .crawling
        return pause(delay)
    }

    private mutating func enterMaze(_ nextKey: () -> Key?) {
        head = Maze.entrance
        tail = Maze.entrance
        direction = .up
        tailDirection = .up
        growing = Game.cellsPerApple
        delay = firstDelay
        timer = Game.timePerApple
        apples = Game.applesPerMaze
        extra = 0
        allEaten = false
        mazeOver = false
        dead = false
        for i in field.indices { field[i] = .empty }
        while nextKey() != nil {}
        events.append(.cleared)
        Maze.build(maze) { cell, brick in
            if let brick { put(brick: brick, cell) } else { putFloor(cell) }
        }
        putApple()
        openDoor(Maze.entrance)
        events.append(.entered)
        work += 247000
    }
}
