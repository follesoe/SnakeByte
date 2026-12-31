import Foundation
import Testing
@testable import SnakeByteKit

@Test("A climb goes on from its file as if nothing had happened", arguments: mazes) func saving(_ recording: Recording) throws {
    var playback = Playback(recording), saved = 0, largest = 0, phases: Set<Climb.Phase> = [], failed = false
    playback.play(recording, each: { playback in
        guard playback.frames % 53 == 0, playback.climb.steering.typed.isEmpty, playback.climb.phase != .onTheRoof else { return }
        // from the end of the stairs it goes on in the next maze, see below
        guard playback.climb.phase != .leaving || !playback.climb.game.isBetweenMazes, let file = playback.climb.stopped?.file else { return }
        guard var climb = Climb(file) else {
            failed = true
            return
        }
        climb.beginsGently = false
        // another device has another clock, and some time goes by
        climb.frame(now: 7_000)
        climb.frame(now: 9_000)
        climb.frame(now: playback.now)
        #expect(climb.trail.nose == playback.climb.trail.nose && climb.seconds == playback.climb.seconds)
        climb.frame(now: playback.climb.clock)
        climb.resume()
        playback.climb = climb
        phases.insert(climb.phase)
        saved += 1
        largest = max(largest, file.count)
    })
    #expect(!failed && saved > 10 && phases.contains(.playing) && phases.contains(.leaving))
    // the swing after a late key is not in the file, and that is at most half a cell
    #expect(playback.fastest < 0.75, "the nose jumps")
    #expect(largest < 12_000)
}

@Test("A climb that was kept on the roof goes on in the first maze at the next stage") func savingOnTheRoof() throws {
    var playback = Playback(mazes[29])
    playback.play(mazes[29], until: { $0.phase == .leaving && $0.game.maze == 30 })
    var now = playback.now
    while playback.climb.phase == .leaving { now += 1.0 / 60; playback.climb.frame(now: now) }
    #expect(playback.climb.phase == .onTheRoof)
    let stage = playback.climb.game.stage
    let file = try #require(playback.climb.stopped?.file)
    var climb = try #require(Climb(file))
    #expect(climb.game.maze == 1 && climb.game.stage == min(4, stage + 1) && climb.phase == .waiting)
    climb.frame(now: 3)
    climb.resume()
    now = 3
    while climb.phase == .waiting && now < 10 { now += 1.0 / 60; climb.frame(now: now) }
    #expect(climb.phase == .playing && now > 3.4 && now < 6)
}

@Test("A climb that was kept at the end of the stairs goes on at the entrance of the next maze", arguments: [1, 6, 30]) func savingOnTheStairs(_ maze: Int) throws {
    var climb = Climb(minute: 3, second: 8, maze: maze, of: maze == 6 ? 6 : Maze.count), pilot = Pilot(), now = 0.0
    func isThere() -> Bool { climb.phase == .leaving && climb.game.isBetweenMazes }
    while !isThere(), climb.phase != .over, now < 600 {
        now += 1.0 / 60
        climb.frame(now: now)
        pilot.steer(&climb)
    }
    #expect(isThere())
    let next = maze == 1 ? 2 : 1, score = climb.game.score, played = climb.played, file = try #require(climb.stopped?.file)
    // the one that is still played goes on up there
    #expect(isThere() && !climb.isPaused)
    var saved = try #require(Climb(file))
    #expect(saved.phase == .waiting && saved.game.maze == next && saved.game.stage == (next == 1 ? 2 : 1))
    #expect(saved.game.score == score && saved.played == played && saved.trail.nose <= 1 && saved.gate == nil)
    saved.resume()
    now = 50
    while saved.phase == .waiting && now < 60 { saved.frame(now: now); now += 1.0 / 60 }
    // nobody comes up the stairs any more
    #expect(saved.phase == .playing && now < 53 && !saved.takeNews().contains { if case .entered = $0 { true } else { false } })
}

@Test("A climb that was kept at an entrance sets off at once, whatever its clock said there", arguments: [900.0, 0.5]) func savingAtTheEntrance(_ clock: Double) throws {
    var climb = Climb(minute: 1, second: 2, maze: 4)
    climb.frame(now: clock)
    #expect(climb.phase == .waiting)
    let file = try #require(climb.stopped?.file)
    climb = try #require(Climb(file))
    climb.resume()
    var now = 100.0
    while climb.phase == .waiting && now < 110 { climb.frame(now: now); now += 1.0 / 60 }
    #expect(climb.phase == .playing && now < 103 && climb.played < 3 && climb.seconds >= 0)
}

@Test("Nothing goes on that is over, and nothing that makes no sense") func broken() throws {
    var climb = Climb(minute: 1, second: 2, maze: 3)
    var now = 0.0
    while climb.phase != .playing { climb.frame(now: now); now += 0.01 }
    let file = try #require(climb.stopped?.file), text = String(decoding: file, as: UTF8.self)
    #expect(Climb(file)?.game.maze == 3)
    #expect(Climb(Data()) == nil && Climb(file.dropLast(9)) == nil)
    let bad = text.replacingOccurrences(of: "\"maze\":3", with: "\"maze\":31")
    #expect(bad != text && Climb(Data(bad.utf8)) == nil)
    climb.end()
    while climb.phase != .over && now < 20 { climb.frame(now: now); now += 0.01 }
    #expect(climb.phase == .over && climb.stopped == nil)
}

@Test("Two devices agree on the climbs, whoever asks first") func climbs() {
    func climb(_ maze: Int) -> Climb {
        var climb = Climb(minute: 1, second: 2, maze: maze)
        // who is in a higher maze has played longer
        for i in 0..<maze { climb.frame(now: Double(i) / 60) }
        return climb
    }
    let day = Date(timeIntervalSince1970: 1_800_000_000), ids = (0..<5).map { _ in UUID() }
    var phone = SavedClimbs(), television = SavedClimbs()
    phone.keep(ids[0], climb(4), date: day)
    television.keep(ids[1], climb(9), date: day + 10)
    #expect(phone.merged(with: television) == television.merged(with: phone))
    phone = phone.merged(with: television)
    #expect(phone.open.map(\.maze) == [9, 4] && phone.merged(with: phone) == phone)
    // the television goes on with the climb of the phone
    television = phone
    television.keep(ids[0], climb(6), date: day + 20)
    #expect(phone.merged(with: television).open.map(\.maze) == [6, 9])
    // also when the clock of the phone is wrong, and it still has the old one
    var wrong = phone
    wrong.keep(ids[0], climb(5), date: day + 5000)
    #expect(wrong.merged(with: television).entry(ids[0])?.maze == 6 && television.merged(with: wrong).entry(ids[0])?.maze == 6)
    // and it ends there, and what the phone still has is no way back
    television.end(ids[0], climb(6), date: day + 30)
    phone.keep(ids[0], climb(5), date: day + 40)
    #expect(phone.merged(with: television).open.map(\.id) == [ids[1]] && television.merged(with: phone).open.map(\.id) == [ids[1]])
    // only the last three stay
    for i in 1..<5 { phone.keep(ids[i], climb(10 + i), date: day + 100 + Double(i)) }
    #expect(phone.open.map(\.maze) == [14, 13, 12])
}

@Test("Two lists of scores become one") func sharedScores() throws {
    var phone = HighScores(), television = HighScores()
    for score in 1...6 {
        phone.name(phone.enter(score: score * 100, seconds: score)!, "Phone")
        television.name(television.enter(score: score * 90, seconds: score)!, "Television")
    }
    let both = phone.merged(with: television)
    #expect(both.entries.map(\.score) == [600, 540, 500, 450, 400, 360, 300, 270])
    // the same on both sides, or they would write to each other for ever
    #expect(both == television.merged(with: phone) && both.merged(with: television) == both)
    // a name that came later
    let late = television.enter(score: 1000, seconds: 5)!
    phone = phone.merged(with: television)
    #expect(phone.entries[0].name == "")
    television.name(late, "Eve")
    #expect(phone.merged(with: television).entries[0].name == "Eve" && television.merged(with: phone).entries[0].name == "Eve")
    // a list from before there was iCloud counts 1, 2, 3 on every device
    let old = Data(#"{"entries":[{"id":1,"name":"Adam","score":900,"seconds":70}],"lastName":"Adam"}"#.utf8)
    let first = try JSONDecoder().decode(HighScores.self, from: old), again = try JSONDecoder().decode(HighScores.self, from: JSONEncoder().encode(first))
    #expect(first == again && first.merged(with: again).entries.count == 1 && first.entries[0].id > 1000)
}

@Test("Every part and stage is worth something, once one is there") func trophies() {
    #expect(Trophy.earned(maze: 1, stage: 1).isEmpty)
    #expect(Trophy.earned(maze: 2, stage: 1) == [.firstGate])
    #expect(Trophy.earned(maze: 30, stage: 1) == [.firstGate, .second, .third, .fourth, .fifth])
    #expect(Trophy.earned(maze: 30, stage: 1, isOnTheRoof: true).contains(.roof))
    #expect(Trophy.earned(maze: 1, stage: 4) == Set(Trophy.allCases))
}

@Test("Every apple that is seen can be eaten, also when three more come and one would be under the head") func applesUnderTheHead() {
    var under = 0
    for minute in 0..<3 {
        for second in 0..<60 {
            var climb = Climb(minute: minute, second: second), now = 0.0
            while climb.phase != .over && now < 60 {
                now += 1.0 / 30
                climb.frame(now: now)
                guard climb.phase == .playing else { continue }
                let game = climb.game, sides: [Key] = [.turnLeft, .turnRight]
                if game.crashes(), let side = sides.first(where: { !game.crashes(after: $0) }) { climb.type(side) }
                if climb.apples.contains(where: { !$0.isEaten && game[$0.cell] != .apple }) { under += 1; break }
            }
        }
    }
    #expect(under == 0)
}
