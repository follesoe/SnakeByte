import Testing
import simd
@testable import SnakeByteKit

private let picture = 1.0 / 60

/// The snake's body by the rules, without what is still in the door
private func body(_ snake: Arena.Snake) -> [Cell] {
    guard snake.phase != .crashed else { return [] }
    return (snake.trail.tail...snake.trail.head).map(snake.trail.cell).filter { 2..<Maze.height ~= $0.y }
}

private extension Arena {
    mutating func wait(_ seconds: Double) { for _ in 0..<Int(seconds / picture) { frame(picture) } }

    /// Until something is so, for a minute at most
    mutating func wait(until what: (Arena) -> Bool) -> Bool {
        for _ in 0..<3600 {
            if what(self) { return true }
            frame(picture)
        }
        return false
    }

    var free: [Apple] { apples.filter { !$0.isEaten } }
}

@Suite struct DuelTests {
    @Test("Two that play by themselves finish every maze, and nothing goes through anything", arguments: Duel.Mode.allCases, Array(stride(from: 1, through: Maze.count, by: 1)))
    func plays(_ mode: Duel.Mode, _ maze: Int) {
        var duel = Duel(mode, maze: maze, seed: UInt64(maze) * 31), seconds = 0.0, noses = [Vector?](repeating: nil, count: 2), pilot = Pilot(), heads: [Cell] = []
        let walls = Maze.walls(maze)
        while !duel.isDecided, seconds < 400 {
            pilot.steer(&duel)
            duel.frame(picture)
            seconds += picture
            for player in 0..<2 {
                let snake = duel.snake(of: player), nose = snake.isAlive ? snake.trail.place(snake.trail.nose).at : nil
                if let nose, let before = noses[player], snake.phase == .crawling, simd_distance(nose, before) >= 1 { Issue.record("a jump") }
                noses[player] = nose
            }
            let now = (0..<2).map { duel.snake(of: $0).head }
            guard now != heads else { continue }
            heads = now
            for arena in duel.arenas {
                let bodies = arena.snakes.flatMap(body), inside = Set(bodies)
                #expect(inside.count == bodies.count && inside.isDisjoint(with: walls))
                // the rules know of nothing else than walls and snakes
                for y in 2..<Maze.height {
                    for x in 2..<Maze.width where (arena[Cell(x, y)] == .deadly) != (walls.contains(Cell(x, y)) || inside.contains(Cell(x, y))) {
                        Issue.record("\(x), \(y) is not what it seems")
                    }
                }
                #expect(!arena.free.isEmpty || arena.gateIsOpen || arena.isOver)
            }
        }
        #expect(duel.isDecided, "after \(seconds) seconds")
        #expect(duel.won.reduce(0, +) == (duel.roundWinner == nil ? 0 : 1))
        if mode == .together { #expect(duel.snake(of: 0).eaten != duel.snake(of: 1).eaten) }
    }

    @Test("A snake is as quick as when one plays alone") func pace() {
        var climb = Climb(minute: 1, second: 2, maze: 1), arena = Arena(maze: 1, doors: [.below], goal: .gate, seed: 1), now = 0.0
        climb.frame(now: 0)
        func measure(_ frame: () -> Int) -> Double {
            var began: Double?
            now = 0
            for _ in 0..<4000 {
                now += 1.0 / 240
                let head = frame()
                if head == 1, began == nil { began = now }
                if head == 16 { return now - (began ?? 0) }
            }
            return 0
        }
        let alone = measure { climb.frame(now: now); return climb.trail.head }
        let here = measure { arena.frame(1.0 / 240); return arena.snakes[0].trail.head }
        #expect(abs(alone - here) < 0.05 && alone > 1, "\(alone) and \(here) seconds")
    }

    @Test("Side by side, the apples are in the same places, and out through the gate wins") func apart() {
        var duel = Duel(.apart, maze: 8, seed: 5), places: [[Int: Cell]] = [[:], [:]], covered = 0
        let pilot = Pilot()
        #expect(duel.arenas.count == 2 && duel.arenas[0].apples.map(\.cell) == duel.arenas[1].apples.map(\.cell))
        // the second one sets off much later
        for i in 0..<20000 where !duel.isDecided {
            if i % 3 == 0 { duel.steer(0, Key(pilot.way(for: 0, in: duel.arenas[0]))) }
            if i > 600, i % 3 == 0 { duel.steer(1, Key(pilot.way(for: 0, in: duel.arenas[1]))) }
            duel.frame(picture)
            for (j, arena) in duel.arenas.enumerated() { for apple in arena.apples { places[j][apple.id] = apple.cell } }
        }
        for (id, cell) in places[1] where places[0][id] != nil && places[0][id] != cell { covered += 1 }
        #expect(duel.roundWinner == 0 && duel.won == [1, 0] && duel.snake(of: 0).phase == .leaving)
        #expect(covered <= 2, "only where a snake lay in the way")
        // the winner goes up the stairs, and the other one stays where it is
        let nose = duel.snake(of: 1).trail.nose
        for _ in 0..<90 { duel.frame(picture) }
        #expect(duel.snake(of: 0).trail.nose > duel.snake(of: 1).trail.nose || duel.snake(of: 1).trail.nose - nose <= 1)
        #expect(duel.snake(of: 1).trail.nose - nose <= 1)
        // it does not climb for ever, however long the players look at who has won
        for _ in 0..<3600 { duel.frame(picture) }
        let winner = duel.snake(of: 0), gate = winner.gate ?? 0
        #expect(winner.isGone && winner.trail.cell(gate) == Maze.exit && winner.trail.head - gate < 100)
    }

    @Test("A crash costs an apple, and the snake comes back through its door as long as its apples") func crash() {
        for goal in [Arena.Goal.apples, .gate] {
            var arena = Arena(maze: 1, doors: goal == .apples ? [.below, .above] : [.below], goal: goal, seed: 3)
            let pilot = Pilot()
            for i in 0..<6000 where arena.snakes[0].eaten < 3 && !arena.isOver {
                if i % 3 == 0 { for number in arena.snakes.indices { arena.steer(number, Key(pilot.way(for: number, in: arena))) } }
                arena.frame(picture)
            }
            guard arena.snakes[0].eaten == 3 else { continue }
            // until it runs into something
            #expect(arena.wait { $0.snakes[0].phase == .crashed })
            #expect(arena.snakes[0].eaten == (goal == .apples ? 2 : 3))
            #expect(arena.takeNews().contains(.crashed(0)))
            #expect(arena.wait { $0.snakes[0].phase == .waiting })
            #expect(arena.snakes[0].head == Maze.entrance && !arena.snakes[0].doorIsShut)
            #expect(arena.wait { $0.snakes[0].phase == .crawling })
            let eaten = arena.snakes[0].eaten
            for i in 0..<2400 where arena.snakes[0].trail.head < 34 && arena.snakes[0].phase == .crawling && !arena.isOver {
                if i % 3 == 0 { arena.steer(0, Key(pilot.way(for: 0, in: arena))) }
                arena.frame(picture)
            }
            let snake = arena.snakes[0]
            if snake.phase == .crawling && snake.trail.head == 34 && snake.eaten == eaten { #expect(snake.trail.head - snake.trail.tail == 6 * ((goal == .apples ? snake.eaten : 10 - arena.left) + 1)) }
        }
    }

    @Test("Nose to nose, both crash, and neither loses more than it has") func noseToNose() {
        // nobody steers in the first maze, where the way from door to door is free
        var arena = Arena(maze: 1, doors: [.below, .above], goal: .apples, seed: 11)
        #expect(arena.wait { $0.snakes[0].phase == .crashed })
        #expect(arena.snakes[1].phase == .crashed && arena.snakes.map(\.eaten) == [0, 0])
        #expect(abs(arena.snakes[0].head.y - arena.snakes[1].head.y) <= 2)
        #expect(arena.wait { $0.snakes.allSatisfy { $0.phase == .crawling } })
    }

    @Test("In front of a wall one snake stops for a moment, and the other one goes on") func grace() throws {
        var arena = Arena(maze: 1, doors: [.below, .above], goal: .apples, seed: 11)
        #expect(arena.wait { $0.snakes[0].trail.head == 5 })
        arena.steer(0, .left)
        #expect(arena.wait { $0.snakes[1].trail.head == 7 })
        arena.steer(1, .left)
        #expect(arena.wait { $0.snakes[0].head.x == 2 })
        let other = arena.snakes[1].trail.head
        // it is in the last cell for its own time, and two more
        arena.wait(0.22)
        #expect(arena.snakes[0].isAlive && arena.snakes[0].head.x == 2)
        arena.steer(0, .up)
        arena.wait(0.05)
        #expect(arena.snakes[0].head == Cell(2, 18) && arena.snakes[0].isAlive)
        #expect(arena.snakes[1].trail.head > other || arena.snakes[1].phase == .crashed)
    }

    @Test("Nobody comes in while the way in front of the door is taken") func door() {
        var arena = Arena(maze: 1, doors: [.below, .above], goal: .apples, seed: 11, wait: 0.1)
        let pilot = Pilot()
        var isTaken = false
        for i in 0..<30000 where !arena.isOver {
            // the first one stays near the door of the other one, which only runs into walls
            if i % 3 == 0 { arena.steer(0, Key(pilot.way(for: 0, in: arena))) }
            let before = arena.snakes[1]
            arena.frame(picture)
            if before.phase == .waiting, arena.snakes[1].phase == .crawling {
                #expect(!body(arena.snakes[0]).contains(Cell(Maze.door, 2)))
                isTaken = true
            }
        }
        #expect(isTaken)
    }

    @Test("Whoever runs into the door of the other one crashes alone") func occupied() {
        var times = 0
        for late in stride(from: 0.0, through: 0.6, by: 0.1) {
            var arena = Arena(maze: 1, doors: [.below, .above], goal: .apples, seed: 5)
            // the first one runs into the wall, and the other one comes down the middle while it waits in its door
            var plan: [(at: Double, snake: Int, to: Direction)] = [(1.9, 0, .left), (2.2 + late, 1, .left), (2.5 + late, 1, .down), (2.9 + late, 1, .right), (3.2 + late, 1, .down)]
            for _ in 0..<420 {
                let before = arena.snakes
                arena.frame(picture)
                while let next = plan.first, arena.clock > next.at { arena.steer(next.snake, Key(next.to)); plan.removeFirst() }
                guard before[0].phase == .waiting, before[1].phase == .crawling, arena.snakes[1].phase == .crashed, before[1].head.next(.down) == Maze.entrance else { continue }
                times += 1
                #expect(arena.snakes[0].phase == .waiting && arena.snakes[0].eaten == before[0].eaten)
                #expect(arena.takeNews().contains(.crashed(1)) && !arena.takeNews().contains(.crashed(0)))
                // and as soon as there is room it sets off
                #expect(arena.wait { $0.snakes[0].phase == .crawling && $0.snakes[1].phase != .crawling })
                break
            }
        }
        #expect(times > 0)
    }

    @Test("With as many apples for both, the next one decides") func tie() {
        var ties = 0
        for seed in 0..<24 as Range<UInt64> {
            var duel = Duel(.together, maze: 1 + Int(seed) % 6, seed: seed), pilot = Pilot()
            for _ in 0..<24000 where !duel.isDecided {
                pilot.steer(&duel)
                duel.frame(picture)
                for (_, news) in duel.takeNews() where news == .nextDecides {
                    ties += 1
                    #expect(duel.arenas[0].isTied && duel.arenas[0].left == 1 && duel.snake(of: 0).eaten == duel.snake(of: 1).eaten && duel.arenas[0].free.count == 1)
                }
            }
            #expect(duel.isDecided && duel.roundWinner != nil)
        }
        #expect(ties > 0)
    }

    @Test("When nobody comes for the apple, more of them come, and alone one has to eat those too") func late() {
        for goal in [Arena.Goal.apples, .gate] {
            var arena = Arena(maze: 1, doors: goal == .apples ? [.below, .above] : [.below], goal: goal, seed: 2)
            var isLate = false
            for _ in 0..<6000 where !isLate {
                // round and round in the middle
                for i in arena.snakes.indices where arena.snakes[i].trail.head > 4 + 4 * i {
                    let head = arena.snakes[i].head, ahead = head.next(arena.heading(i)).next(arena.heading(i))
                    if arena[ahead] != .empty || arena.snakes[i].trail.head % 5 == 0 { arena.steer(i, .turnLeft) }
                }
                arena.frame(picture)
                isLate = arena.takeNews().contains(.tooLate)
            }
            #expect(isLate)
            #expect(goal == .gate ? arena.extra == 3 : arena.extra == 0)
            #expect(arena.free.count > 1)
        }
    }

    @Test("When both are out at the same moment, nobody has won the maze, and the next one comes") func draw() {
        var duel = Duel(.apart, maze: 1, seed: 31), pilot = Pilot()
        for _ in 0..<24000 where !duel.isDecided {
            pilot.steer(&duel)
            duel.frame(picture)
        }
        #expect(duel.isDecided && duel.roundWinner == nil && duel.won == [0, 0])
        duel.goOn()
        #expect(duel.maze == 2 && !duel.isDecided)
    }

    @Test("Three mazes win, the doors change, and after the last maze that is open comes the first one", arguments: Duel.Mode.allCases)
    func match(_ mode: Duel.Mode) {
        var duel = Duel(mode, maze: 5, of: 1...6, seed: 77), mazes: [Int] = [], pilot = Pilot()
        while duel.winner == nil, mazes.count < 12 {
            mazes.append(duel.maze)
            if mode == .together { #expect(duel.snake(of: 0).door == (duel.round % 2 == 0 ? .below : .above) && duel.snake(of: 1).door != duel.snake(of: 0).door) }
            // side by side, two that think alike would always be out at the same moment
            let late = duel.round % 3 == 1 ? 0 : 1
            for i in 0..<24000 where !duel.isDecided {
                pilot.steer(&duel, for: i < 300 && mode == .apart ? [1 - late] : [0, 1])
                duel.frame(picture)
            }
            let won = duel.won
            duel.goOn()
            #expect(duel.won == won && (duel.winner != nil || !duel.isDecided))
        }
        #expect(duel.won.max() == 3 && duel.won[duel.winner ?? 0] == 3)
        #expect(mazes.prefix(3) == [5, 6, 1])
        #expect(duel.eaten.reduce(0, +) > 0)
    }
}
