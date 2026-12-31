import Testing
import simd
@testable import SnakeByteKit

/// A climb in front of one player, 240 pictures a second, on a clock that costs no time.
private struct Player {
    var climb: Climb
    var now = 10.0
    /// When the snake came into the cell where it is, and how long it took for the one before
    var arrived = 10.0, step = 0.0

    init(maze: Int) {
        climb = Climb(minute: 12, second: 34, maze: maze)
        climb.frame(now: now)
    }

    var isAlive: Bool { climb.phase == .playing || climb.phase == .waiting }

    mutating func picture() {
        let cell = climb.game.head
        now += 1.0 / 240
        climb.frame(now: now)
        guard climb.game.head != cell else { return }
        step = now - arrived
        arrived = now
    }

    mutating func wait(_ seconds: Double) {
        let end = now + seconds
        while now < end { picture() }
    }

    /// Until the snake has gone on by a cell, or never will.
    mutating func go(cells: Int = 1) {
        for _ in 0..<cells {
            let cell = climb.game.head, end = now + 3
            while climb.game.head == cell, isAlive, now < end { picture() }
        }
    }

    /// Straight on into the last cell before a wall. False if there is no turn that saves the snake.
    mutating func goToWall() -> Bool {
        while isAlive, !climb.game.crashes() { go() }
        return free != nil
    }

    var free: Direction? {
        let way = climb.game.direction
        return [way.toLeft, way.toRight].first { !climb.game.crashes(after: Key($0)) }
    }
}

@Test("In front of a wall a turn may come two cells too late", arguments: 1...Maze.count) func grace(_ maze: Int) throws {
    var player = Player(maze: maze)
    guard player.goToWall() else { return }
    let way = try #require(player.free), step = player.step
    for late in [-0.5, 0.2, 1, 1.8] {
        var other = player
        other.wait((1 + late) * step)
        #expect(other.isAlive && other.climb.game.head == player.climb.game.head)
        #expect(late < 0 || abs(other.climb.trail.nose - Float(other.climb.trail.head + 1)) < 0.01, "the snake waits in front of the wall")
        let before = other.now
        other.climb.type(Key(way))
        other.go()
        #expect(other.isAlive && other.climb.game.direction == way, "\(late) steps late")
        #expect(late < 0 || other.now - before < 0.01, "it turns at once")
        // and it goes on at its own pace, or only a little slower because it has eaten
        other.go()
        if other.isAlive { #expect(other.step > 0.9 * step && other.step < step + 0.06) }
    }
    var tooLate = player
    tooLate.wait(3.2 * step)
    #expect(tooLate.climb.phase == .crashed)
}

@Test("A turn that comes too early waits up to three cells for an opening", arguments: 1...Maze.count) func early(_ maze: Int) {
    var player = Player(maze: maze), waited = 0
    while player.isAlive, !player.climb.game.crashes() {
        for isLeft in [true, false] {
            let key = Key(isLeft ? player.climb.game.direction.toLeft : player.climb.game.direction.toRight)
            guard player.climb.game.crashes(after: key) else { continue }
            // how far it is to the opening, if nobody steers
            var straight = player, cells = 0
            while cells <= Steering.patience, straight.climb.game.crashes(after: key), !straight.climb.game.crashes() {
                straight.go()
                cells += 1
            }
            let opens = !straight.climb.game.crashes(after: key) && cells <= Steering.patience
            var other = player
            other.climb.type(key)
            #expect(other.climb.heading == player.climb.game.direction)
            other.go(cells: cells)
            #expect(other.isAlive && other.climb.game.direction == player.climb.game.direction)
            guard opens else { continue }
            waited += 1
            other.go()
            #expect(other.isAlive && other.climb.game.direction == key.direction, "\(cells) cells early")
        }
        player.go()
    }
    #expect(waited > 0)
}

@Test("A turn that waits for too long is forgotten") func forgotten() {
    var tried = 0
    for maze in 1...Maze.count {
        var player = Player(maze: maze)
        while player.isAlive, !player.climb.game.crashes() {
            let key = Key(player.climb.game.direction.toLeft)
            var straight = player, cells = 0
            while cells < 8, straight.climb.game.crashes(after: key), !straight.climb.game.crashes() {
                straight.go()
                cells += 1
            }
            if cells > Steering.patience + 1, !straight.climb.game.crashes() {
                tried += 1
                player.climb.type(key)
                player.go(cells: cells)
                #expect(player.isAlive && player.climb.steering.typed.isEmpty && player.climb.game.direction == .up)
            }
            player.go()
        }
    }
    #expect(tried > 0)
}

@Test("While a turn waits, the player can think better of it") func correction() {
    var tried = 0
    for maze in 1...Maze.count {
        var player = Player(maze: maze)
        while player.isAlive, !player.climb.game.crashes() {
            let way = player.climb.game.direction
            if player.climb.game.crashes(after: Key(way.toLeft)), !player.climb.game.crashes(after: Key(way.toRight)) {
                tried += 1
                var other = player
                other.climb.type(Key(way.toLeft))
                other.climb.type(Key(way.toRight))
                other.go()
                #expect(other.isAlive && other.climb.game.direction == way.toRight)
            }
            player.go()
        }
    }
    #expect(tried > 0)
}

@Test("A pause in front of a wall takes nothing from the moment that is left, and neither does another day") func pauseAtWall() throws {
    var player = Player(maze: 1)
    let canBeSaved = player.goToWall()
    #expect(canBeSaved)
    let way = try #require(player.free), step = player.step
    player.wait(2 * step)
    #expect(player.isAlive)

    let file = try #require(player.climb.stopped?.file)
    var later = player
    later.climb = try #require(Climb(file))
    later.now = 7_000
    later.climb.frame(now: later.now)

    player.climb.pause()
    player.wait(5)
    for var climber in [player, later] {
        climber.climb.resume()
        climber.wait(0.7 * step)
        #expect(climber.isAlive)
        climber.climb.type(Key(way))
        climber.go()
        #expect(climber.isAlive && climber.climb.game.direction == way)
    }
}

@Test("Who has enough does not have to wait for the wall") func endAtWall() {
    var player = Player(maze: 1)
    let canBeSaved = player.goToWall()
    #expect(canBeSaved)
    player.wait(1.5 * player.step)
    player.climb.end()
    player.wait(0.02)
    #expect(player.climb.game.gameOver)
}
