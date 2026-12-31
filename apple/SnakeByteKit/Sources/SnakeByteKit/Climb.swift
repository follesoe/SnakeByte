import Foundation
import simd

/// A whole game as one sees it: the rules, their clock, and the snake that moves smoothly between their steps.
///
/// `frame` is called for each picture. It lets the rules go on when the original would have, and what happened in between is
/// in `takeNews`.
public struct Climb: Codable, Sendable {
    public enum Phase: String, Codable, Sendable {
        /// At the entrance of a maze, before the snake sets off
        case waiting
        case playing
        /// On the stairs to the next maze
        case leaving
        case crashed
        /// Above the last maze. The rules wait for `goOn`.
        case onTheRoof
        case over
    }

    public enum News: Equatable, Sendable {
        case entered(climbing: Bool)
        case swallowed(Cell, points: Int)
        case appleCame(Cell)
        case tooLate
        case hurry
        case gateOpened
        case crashed
        case perfect(points: Int)
        case climbing
        case onTheRoof
        case over
    }

    public struct Apple: Identifiable, Equatable, Codable, Sendable {
        public let id: Int
        public let cell: Cell
        /// When it came, on the clock of `seconds`.
        public internal(set) var born: Float
        /// The nose reaches it here, once the rules say that it is eaten.
        var place: Float?
        var points = 0

        public var isEaten: Bool { place != nil }
    }

    /// A game that falls further behind than this, in seconds, does not try to catch up.
    static let late = 0.1

    public private(set) var game: Game
    public private(set) var trail = Trail()
    public private(set) var phase = Phase.waiting
    public private(set) var apples: [Apple] = []
    /// Where swallowed apples are, in cells behind the nose.
    public private(set) var meals: [Float] = []
    public private(set) var exitIsOpen = false, entranceIsShut = false
    public private(set) var isPaused = false
    /// Time in the maze that is not spent in a pause.
    public private(set) var seconds: Float = 0
    /// The same for the high scores, without the time on the roof.
    public private(set) var played = 0.0
    /// When this phase began.
    public private(set) var since: Float = 0

    private(set) var steering = Steering()
    /// The keys of a game that plays itself, one for each time that the rules ask
    private var recorded: ArraySlice<Key?>?
    /// Everything takes as long as in 1983. Otherwise the first mazes are slower, and the way up the stairs is quicker.
    var keepsTime = false
    private var news: [News] = []
    private var began = 0.0, due = 0.0, before: Double?
    private var isHeld = false
    /// It comes from a file, and its clock is that of another day.
    private var isFromFile = false
    private var isOverTheTop = false
    private var lastMaze: Int?
    private var nextID = 0

    private enum CodingKeys: String, CodingKey {
        case game, trail, phase, apples, meals, exitIsOpen, entranceIsShut, isPaused, seconds, played, since
        case began, due, before, isOverTheTop, lastMaze, nextID
    }

    /// Where not all of the mazes are open, it goes around in the first ones.
    public init(minute: Int, second: Int, maze: Int = 1, of mazes: Int = Maze.count) {
        game = Game(minute: minute, second: second)
        game.top = mazes
        game.start(maze: maze)
    }

    /// A game that plays itself. It is seen from the first maze that the keys do not skip.
    public init(_ recording: Recording) {
        self.init(minute: recording.minute, second: recording.second)
        recorded = recording.keys[...]
        keepsTime = true
        var now = 0.0
        let last = recorded!.lastIndex(of: .nextMaze) ?? recorded!.startIndex
        repeat {
            frame(now: now)
            now = due
        } while recorded!.startIndex <= last || phase != .waiting
        before = nil
        seconds = 0
        played = 0
        since = 0
        for i in apples.indices { apples[i].born = 0 }
        news = [.entered(climbing: false)]
    }

    /// The keys of a game that plays itself have run out.
    public var isDone: Bool { recorded?.isEmpty ?? false }

    public mutating func takeNews() -> [News] {
        defer { news.removeAll() }
        return news
    }

    // MARK: For another day

    /// This climb as it is now, in the middle of a step if need be, with its clock stopped. One that is over can't go on.
    public var stopped: Climb? {
        guard phase != .over, !game.gameOver, recorded == nil else { return nil }
        var climb = self
        if phase == .onTheRoof || (phase == .leaving && game.isBetweenMazes) {
            // the show on the roof is over by then, and at the end of the stairs the rules are in the next maze already: it goes on
            // at the entrance of that one
            climb.phase = .onTheRoof
            climb.before = climb.due
            climb.goOn()
        }
        climb.news = []
        climb.steering.clear()
        climb.isPaused = true
        return climb
    }

    /// The number of the cell in the gate on the way of a snake that leaves. From there it goes straight up the stairs, however
    /// long it is.
    public var gate: Int? { phase == .leaving ? trail.head + trail.cell(trail.head).y - Maze.exit.y : nil }

    /// How much quicker a snake is that has nothing left to do but climb the stairs, so many steps after its head was in the gate. It
    /// gets a little quicker with every step, up to twice its pace. More would be too much: this is also when the player takes a breath.
    static func hurry(after steps: Int) -> Double { min(2, pow(1.03, Double(max(0, steps)))) }

    /// The clock of the last picture
    var clock: Double { before ?? 0 }

    /// From a file, if there is a climb in it that can go on.
    public init?(_ file: Data) {
        guard let climb = try? JSONDecoder().decode(Climb.self, from: file), climb.isPaused, climb.game.isSound,
              climb.phase != .over, climb.phase != .onTheRoof, climb.before != nil else { return nil }
        self = climb
        isFromFile = true
    }

    public var file: Data? { try? JSONEncoder().encode(self) }

    // MARK: Keys

    /// Whatever the player does is typed, as on the original's keyboard. The game takes one key for each step.
    public mutating func type(_ key: Key) {
        guard !isPaused, recorded == nil else { return }
        steering.type(key, for: game, isCrawling: phase == .playing || phase == .waiting)
    }

    /// Where the snake goes after all that was typed. A turn that waits for an opening does not count yet.
    public var heading: Direction { steering.heading(game) }

    public mutating func pause() {
        guard phase != .over, phase != .onTheRoof else { return }
        isPaused = true
    }

    public mutating func resume() {
        isPaused = false
        steering.clear()
    }

    /// The player has had enough.
    public mutating func end() {
        isPaused = false
        guard phase != .over else { return }
        if phase == .waiting || phase == .playing, !game.isBetweenMazes, !game.mazeOver, !game.dead { return steering.insist(on: .endGame) }
        // between two mazes the rules do not listen
        enter(.over)
        news.append(.over)
    }

    /// From the roof on to the first maze at the next stage.
    public mutating func goOn() {
        guard phase == .onTheRoof else { return }
        isOverTheTop = false
        lastMaze = nil
        due = before ?? due
        began = due
        advance(at: due)
    }

    // MARK: Time

    /// The next picture. `now` is any clock that goes evenly, in seconds.
    public mutating func frame(now: Double) {
        if isFromFile, let before {
            (began, due) = (began + now - before, due + now - before)
            self.before = now
            isFromFile = false
        }
        let passed = now - (before ?? now)
        if before == nil {
            began = now
            due = now
        }
        before = now
        if isPaused {
            began += passed
            due += passed
            return
        }
        // a picture that took very long is no reason for a jump
        let time = Float(min(passed, 0.1))
        seconds += time
        if phase == .onTheRoof || phase == .over { return }
        played += passed
        while now >= due && phase != .onTheRoof && phase != .over {
            if recorded == nil, steering.hesitates(game, at: now, due: due, step: due - began) {
                isHeld = true
                break
            }
            // the time in front of the wall is not made up for
            if isHeld { due = now }
            isHeld = false
            advance(at: now)
        }

        if (phase == .waiting || phase == .playing) && !game.mazeOver && !game.dead {
            let key = recorded != nil ? recorded!.first ?? nil : steering.waits(game) ? nil : steering.first
            trail.aim(key?.steers(game.direction) ?? game.direction)
        }
        trail.settle(for: time, step: Float(due - began))
        let done = due > began ? clamp(Float((now - began) / (due - began))) : 1
        trail.move(phase == .waiting ? smooth(done) : done)
        live(time)
    }

    private mutating func live(_ time: Float) {
        for i in meals.indices { meals[i] += 7 * time }
        meals.removeAll { $0 > trail.nose - trail.end }
        apples.removeAll { apple in
            guard let place = apple.place, trail.nose >= place + 0.12 else { return false }
            meals.append(0.6)
            news.append(.swallowed(apple.cell, points: apple.points))
            return true
        }
    }

    // MARK: From the rules to the picture

    private mutating func advance(at now: Double) {
        if isOverTheTop && game.isBetweenMazes {
            enter(.onTheRoof)
            news.append(.onTheRoof)
            return
        }
        began = due
        let waits = steering.waits(game)
        let moment = game.advance {
            if recorded != nil { return recorded!.popFirst() ?? nil }
            return waits ? nil : steering.take()
        }
        if waits { steering.waitLonger(game) }
        switch moment {
        case .over:
            enter(.over)
            news.append(.over)
            return
        case .waiting:
            return  // nobody types the original's key for a pause
        case .pause(let rounds, let microseconds):
            let pace = !keepsTime && rounds != Game.longPause ? Pace.of(maze: game.maze, stage: game.stage) : 1
            // the wait in the next door is as long as ever
            let hurry = keepsTime || game.events.contains(.entered) ? 1 : gate.map { Climb.hurry(after: trail.head - $0) } ?? 1
            due += Double(microseconds) * 1e-6 / pace / hurry
            if now - due > Climb.late {
                began += now - due
                due = now
            }
            show(isLong: rounds == Game.longPause)
        }
    }

    private mutating func enter(_ phase: Phase) {
        self.phase = phase
        since = seconds
    }

    private mutating func show(isLong: Bool) {
        var headMoved = false, hasEntered = false
        for event in game.events {
            switch event {
            case .cleared:
                apples.removeAll()
            case .apple(let cell):
                nextID += 1
                apples.append(Apple(id: nextID, cell: cell, born: seconds))
                news.append(.appleCame(cell))
            case .ate(let cell, let points):
                if let i = apples.firstIndex(where: { $0.cell == cell && !$0.isEaten }) {
                    apples[i].place = Float(trail.head + 1)
                    apples[i].points = points
                }
            case .head(let direction, let cell):
                // when three more come, the rules can put one right under the head, and it is gone at once
                apples.removeAll { $0.cell == cell && !$0.isEaten }
                trail.advance(direction)
                headMoved = true
            case .tail:
                trail.tail += 1
            case .entranceShut:
                entranceIsShut = true
            case .gateOpened:
                exitIsOpen = true
                news.append(.gateOpened)
            case .tooLate:
                news.append(.tooLate)
            case .left(let perfect):
                enter(.leaving)
                isOverTheTop = game.maze == Maze.count
                news.append(perfect.map(News.perfect) ?? .climbing)
            case .entered:
                hasEntered = true
            default:
                break
            }
        }
        if hasEntered {
            comeIn()
            return
        }
        if phase == .leaving && !headMoved {
            for _ in 0..<(isLong ? 5 : 1) { trail.climb() }
            if isLong { trail.tail += 4 }
        } else if headMoved && phase == .waiting {
            enter(.playing)
        }
        if game.dead {
            // the head is in the wall now, and the nose stays in front of it
            trail.stay()
            if phase != .crashed {
                enter(.crashed)
                news.append(.crashed)
            }
        } else {
            trail.aim(trail[trail.head].to)
            trail.go(nose: Float(trail.head + 1), tail: Float(min(trail.tail, trail.head - Trail.firstLength)))
        }
        if phase == .playing && !game.allEaten && game.timer <= 20 && game.timer % 4 == 0 { news.append(.hurry) }
    }

    private mutating func comeIn() {
        let climbing = lastMaze != nil && lastMaze != game.maze
        lastMaze = game.maze
        trail = Trail()
        trail.go(nose: 1, tail: -Float(Trail.firstLength))
        trail.move(0)
        meals.removeAll()
        entranceIsShut = false
        exitIsOpen = false
        enter(.waiting)
        news.append(.entered(climbing: climbing))
    }
}
