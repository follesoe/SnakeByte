import Testing
import simd
@testable import SnakeByteKit

/// Plays a recorded maze in front of the player's eyes, 120 pictures a second, on a clock that costs no time.
struct Playback {
    var climb: Climb
    var now = 100.0
    var frames = 0
    var fastest: Float = 0, longestTurn = 0.0, turns = 0, totalTurn = 0.0

    init(_ recording: Recording) {
        climb = Climb(minute: recording.minute, second: recording.second)
        climb.beginsGently = false
    }

    /// Each key is pressed at another moment of the step before the one that takes it.
    mutating func play(_ recording: Recording, until stops: (Climb) -> Bool = { _ in false }, each: (inout Playback) -> Void = { _ in }) {
        var keys = recording.keys[...]
        var pressed: (at: Double, to: Direction)?
        var last: Vector?
        // the same game without pictures, to know when each key is due
        var rules = Game(minute: recording.minute, second: recording.second)
        var pause = 0
        climb.frame(now: now)
        while pause < recording.pauses.count {
            let moment = rules.advance { keys.popFirst() ?? nil }
            guard case .pause(_, let microseconds) = moment else { return }
            pause += 1
            let steps = !rules.mazeOver && !rules.dead && pause < recording.pauses.count
            let key = steps ? keys.first ?? nil : nil
            let until = now + Double(microseconds) * 1e-6, press = now + Double(microseconds) * 1e-6 * Double((pause * 618) % 1000) / 1000
            var typed = key == nil
            var picture = (now * 120).rounded(.up) / 120
            while picture < until {
                climb.frame(now: picture)
                if !typed && picture >= press {
                    let from = climb.game.direction
                    climb.type(key!)
                    typed = true
                    if key!.steers(from) != from && climb.phase == .playing { pressed = (picture, key!.steers(from)) }
                    climb.frame(now: picture)
                }
                each(&self)
                if stops(climb) {
                    now = picture
                    return
                }
                frames += 1
                let place = climb.trail.place(climb.trail.nose)
                if let last, climb.phase == .playing, climb.since < climb.seconds {
                    // what is more than its way in this time is the swing after a late key
                    let way = simd_distance(place.at, last) - Float(1 / 120 / (Double(microseconds) * 1e-6))
                    fastest = max(fastest, way)
                }
                last = climb.phase == .playing ? place.at : nil
                if let (at, to) = pressed {
                    if climb.phase != .playing { pressed = nil }
                    if place.forward.x * Float(to.x) + place.forward.z * Float(to.y) >= 0.5 {
                        turns += 1
                        totalTurn += picture - at
                        longestTurn = max(longestTurn, picture - at)
                        pressed = nil
                    }
                }
                picture += 1.0 / 120
            }
            if !typed { climb.type(key!) }
            now = until
            if climb.phase == .onTheRoof { return }
            #expect(climb.game.maze == rules.maze && climb.game.score == rules.score, "\(recording.name), pause \(pause)")
            if climb.game.score != rules.score { return }
        }
    }
}

let mazes = Recording.all.filter { $0.name.hasPrefix("maze") }

@Test("The game keeps the original's pace, and turns when the key goes down", arguments: mazes)
func pace(_ recording: Recording) {
    var playback = Playback(recording)
    playback.play(recording)
    #expect(playback.frames > 500)
    #expect(playback.fastest < 0.4, "the nose jumps")
    #expect(playback.turns > 5)
    #expect(playback.totalTurn / Double(playback.turns) < 0.07, "turns are late: \(playback.totalTurn / Double(playback.turns)) s")
    print("\(recording.name): \(playback.frames) pictures, \(playback.turns) turns, \(Int(playback.totalTurn / Double(playback.turns) * 1000)) ms from the key to a third of the turn, at most \(Int(playback.longestTurn * 1000)), and it swings at most \(playback.fastest) cells in a picture")
}

@Test("Everything that happens is told once") func news() {
    let recording = mazes[0]
    var playback = Playback(recording)
    var news: [Climb.News] = []
    playback.play(recording, each: { news += $0.climb.takeNews() })
    #expect(news.filter { if case .swallowed = $0 { true } else { false } }.count == 10 + news.filter { $0 == .tooLate }.count * 3)
    #expect(news.filter { $0 == .gateOpened }.count == 1)
    #expect(news.contains(.entered(climbing: false)) && news.contains(.entered(climbing: true)))
}

@Test("After the last maze there is the roof, and then the first maze at the next stage") func roof() {
    let recording = mazes[29]
    // up to where the snake has left the last maze
    var playback = Playback(recording)
    playback.play(recording, until: { $0.phase == .leaving && $0.game.maze == 30 })
    var climb = playback.climb
    #expect(climb.phase == .leaving)
    let stage = climb.game.stage
    var now = playback.now + 1
    climb.frame(now: now)
    while climb.phase == .leaving, now < 200 { now += 1.0 / 60; climb.frame(now: now) }
    #expect(climb.phase == .onTheRoof && climb.takeNews().contains(.onTheRoof))
    for _ in 0..<600 { now += 1.0 / 60; climb.frame(now: now) }
    #expect(climb.phase == .onTheRoof)
    climb.goOn()
    climb.frame(now: now)
    #expect(climb.phase == .waiting && climb.game.maze == 1 && climb.game.lives == 4)
    #expect(climb.game.stage == min(4, stage + 1))
}

@Test("The gate stays where it is while the snake goes up the stairs, however long it is", arguments: [0, 1, 2]) func longWayOut(_ late: Int) {
    var climb = Climb(minute: 1, second: 2), pilot = Pilot(), now = 0.0, wasLate = 0, gates: Set<Int> = [], longest = 0
    while climb.game.maze == 1 || climb.phase == .leaving, climb.phase != .over, now < 400 {
        now += 1.0 / 60
        climb.frame(now: now)
        for news in climb.takeNews() { wasLate = news == .crashed ? 0 : news == .tooLate ? wasLate + 1 : wasLate }
        if let gate = climb.gate {
            gates.insert(gate)
            longest = max(longest, climb.trail.head - gate)
            #expect(climb.trail.cell(gate) == Maze.exit)
        } else if wasLate < late {
            // round and round until more apples come
            if climb.phase == .playing, climb.trail.head > 8, climb.trail.head % 5 == 0, climb.heading == climb.game.direction { climb.type(Key(climb.game.direction.toLeft)) }
        } else {
            pilot.steer(&climb)
        }
    }
    #expect(climb.game.maze == 2 && gates.count == 1 && climb.gate == nil)
    // each three apples more are 18 cells
    #expect(wasLate >= late && longest >= 71 + 18 * late)
}

@Test("A pause stops the clock") func pause() {
    var climb = Climb(minute: 1, second: 2)
    var now = 0.0
    while climb.phase != .playing { climb.frame(now: now); now += 0.01 }
    for _ in 0..<20 { climb.frame(now: now); now += 0.01 }
    let nose = climb.trail.nose, seconds = climb.seconds
    climb.pause()
    for _ in 0..<1000 { climb.frame(now: now); now += 0.01 }
    #expect(climb.trail.nose == nose && climb.seconds == seconds)
    climb.resume()
    climb.frame(now: now + 0.01)
    #expect(climb.trail.nose > nose && climb.trail.nose < nose + 0.5)
}

@Test("The snake on the title screen never hits anything") func title() {
    var wanderer = Wanderer()
    let walls = Maze.walls(1)
    for _ in 0..<20_000 {
        wanderer.frame(1.0 / 30)
        let cell = wanderer.trail.cell(wanderer.trail.head)
        #expect(!walls.contains(cell) || cell.y >= Maze.height)
    }
}

@Test("In a high picture the snake on the title stays between the mountain and the menu", arguments: [
    (402, 874, 0.71), (375, 667, 0.64), (440, 956, 0.73), (834, 1194, 0.72), (375, 667, 0.6),
] as [(Float, Float, Float)]) func meadow(wide: Float, high: Float, menu: Float) {
    let aspect = wide / high, meadow = Camera.meadow(aspect: aspect, above: menu)
    print("\(Int(wide)) x \(Int(high)): \(meadow.columns), \(meadow.rows)")
    #expect(meadow != .all && meadow.columns.count >= 7 && meadow.rows.count >= 4)
    var wanderer = Wanderer(), seen = 0, eaten: Set<Int> = []
    wanderer.stay(in: meadow)
    let count = 6000
    for _ in 0..<count {
        wanderer.frame(1.0 / 30)
        let trail = wanderer.trail, shot = Camera.title(seconds: wanderer.seconds, aspect: aspect, menu: menu), at = shot.place(of: trail.place(trail.nose).at, aspect: aspect)
        if 0...1 ~= at.x && 0.4...menu ~= at.y { seen += 1 }
        #expect(!Maze.walls(1).contains(trail.cell(trail.head)))
        for apple in wanderer.apples where apple.born > 0 { eaten.insert(apple.id) }
    }
    #expect(Double(seen) / Double(count) > 0.97, "seen in \(seen) of \(count) pictures")
    // one that never comes to the apples would not get far: they have to lie where it goes
    #expect(eaten.count > 20)
    // the phone is turned, and turned back
    wanderer.stay(in: .all)
    for _ in 0..<900 { wanderer.frame(1.0 / 30) }
    wanderer.stay(in: meadow)
    for _ in 0..<300 { wanderer.frame(1.0 / 30) }
    #expect(meadow.contains(wanderer.trail.cell(wanderer.trail.head)))
}

@Test("The snake comes to rest on the roof and looks up") func roofWay() {
    var roof = Roof(), last = roof.place(roof.nose).at, fastest: Float = 0
    for _ in 0..<800 {
        roof.frame(1.0 / 60)
        let now = roof.place(roof.nose).at
        fastest = max(fastest, simd_distance(now, last) * 60)
        last = now
    }
    #expect(roof.raised == 1 && last.y > 2)
    #expect(fastest < 20)
}

@Test("Only the best eight stay on the list") func highScores() {
    var scores = HighScores()
    #expect(scores.enter(score: 0, seconds: 1) == nil)
    for score in 1...8 { #expect(scores.enter(score: score * 10, seconds: score) != nil) }
    #expect(scores.enter(score: 5, seconds: 1) == nil)
    let id = scores.enter(score: 45, seconds: 9)!
    #expect(scores.rank(id) == 5 && scores.entries.count == 8 && scores.best == 80)
    let name = scores.name(id, "  Somebody   with a long name")
    #expect(name == "Somebody wit" && scores.entries[4].name == name)
    let next = scores.enter(score: 100, seconds: 9)!
    #expect(scores.entries[0].id == next && scores.entries[0].name == "")
}

@Test("A game plays itself from the maze that it was recorded in", arguments: mazes) func demo(_ recording: Recording) {
    var climb = Climb(recording)
    let maze = Int(recording.name.suffix(2))!
    #expect(climb.game.maze == maze && climb.phase == .waiting)
    var now = 5.0, swallowed = 0
    while climb.game.maze == maze && climb.phase != .onTheRoof && now < 200 {
        climb.frame(now: now)
        now += 1.0 / 60
        for case .swallowed in climb.takeNews() { swallowed += 1 }
    }
    #expect(swallowed >= 10 && climb.phase != .crashed && climb.phase != .over)
}

@Test("Where only six mazes are open, the first one comes after them, at the next stage and without a roof") func around() {
    var climb = Climb(minute: 1, second: 2, maze: 5, of: 6), pilot = Pilot(), now = 0.0, came: [[Int]] = [], news: [Climb.News] = []
    while climb.phase != .over, came.last != [2, 2], now < 1200 {
        pilot.steer(&climb)
        climb.frame(now: now)
        now += 1.0 / 60
        for next in climb.takeNews() {
            news.append(next)
            if case .entered = next, came.last != [climb.game.maze, climb.game.stage] { came.append([climb.game.maze, climb.game.stage]) }
        }
    }
    #expect(came == [[5, 1], [6, 1], [1, 2], [2, 2]])
    #expect(!news.contains(.onTheRoof) && climb.game.score > 0)
}

@Test("Without anybody to steer it, a climb is over after three lives") func over() {
    var climb = Climb(minute: 1, second: 2), now = 0.0, news: [Climb.News] = []
    while climb.phase != .over, now < 120 {
        climb.frame(now: now)
        now += 1.0 / 60
        news += climb.takeNews()
    }
    #expect(news.count { $0 == .crashed } == 3 && news.last == .over && climb.game.lives == 0)
}

@Test("Whenever the player has had enough, it is over at once", arguments: [Climb.Phase.waiting, .playing, .crashed, .leaving]) func enough(_ phase: Climb.Phase) {
    var climb = Climb(minute: 1, second: 2), pilot = Pilot(), now = 0.0, news: [Climb.News] = []
    while climb.phase != phase, now < 300 {
        if phase == .leaving { pilot.steer(&climb) }
        climb.frame(now: now)
        now += 1.0 / 60
    }
    #expect(climb.phase == phase)
    _ = climb.takeNews()
    let score = climb.game.score, end = now + 1.2
    climb.end()
    while now < end {
        climb.frame(now: now)
        now += 1.0 / 60
        news += climb.takeNews()
    }
    #expect(climb.phase == .over && climb.game.score == score && climb.stopped == nil)
    #expect(news.count { $0 == .over } == 1 && !news.contains(.entered(climbing: false)) && !news.contains(.entered(climbing: true)))
}

struct PaceTests {
    /// Seconds from one cell to the next, soon after the door. Nobody steers, and the first cells are free in every maze.
    private func step(_ frame: (Double) -> Int) -> Double {
        var came: [Int: Double] = [:]
        for i in 0..<4000 {
            let now = Double(i) / 1000, head = frame(now)
            if came[head] == nil { came[head] = now }
            if let first = came[2], let last = came[4] { return (last - first) / 2 }
        }
        return .nan
    }

    private func alone(_ maze: Int) -> Double {
        var climb = Climb(minute: 1, second: 2, maze: maze)
        return step { climb.frame(now: $0); return climb.trail.head }
    }

    private func race(_ maze: Int) -> Double {
        var arena = Arena(maze: maze, doors: [.below], goal: .gate, seed: 3)
        return step { _ in arena.frame(0.001); return arena.snakes[0].trail.head }
    }

    @Test("The first three mazes are slower, and each of them less so", arguments: [(1, 0.75), (2, 0.85), (3, 0.95), (4, 1), (30, 1)])
    func first(maze: Int, pace: Double) {
        #expect(abs(alone(10) / alone(maze) - pace) < 0.02 && abs(race(10) / race(maze) - pace) < 0.02)
        #expect(Pace.of(maze: maze) == pace && Pace.of(maze: maze, stage: 2) == 1)
        print("maze \(maze): \(Int(alone(maze) * 1000)) ms for a cell")
    }
}
