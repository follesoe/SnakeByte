import Foundation
import SnakeByteKit
import SwiftUI
import Testing
@testable import SnakeByte

/// Who steers what, and the way through the pages when two play. The rules are tested in the package.
@Suite(.serialized) struct TwoTests {
    @Test("On a Mac the first one has the arrow keys, and each controller takes over from a hand on the keyboard") func keys() {
        var seats = Seats(pads: 0, hasKeys: true, hasRemote: false)
        #expect(seats.isReady && seats.player(.arrows) == 0 && seats.player(.letters) == 1)
        seats.pads = 1
        #expect(seats.isReady && seats.player(.pad(0)) == 1 && seats.player(.arrows) == 0 && seats.player(.letters) == 0)
        seats.pads = 2
        #expect(seats.isReady && seats.player(.pad(0)) == 0 && seats.player(.pad(1)) == 1)
        #expect(seats.pad(of: 0) == 0 && seats.pad(of: 1) == 1)
        seats.pads = 3
        #expect(seats.player(.pad(2)) == nil)
    }

    @Test("Apple TV needs one controller beside the remote, and a phone needs two") func controllers() {
        var tv = Seats(pads: 0, hasKeys: false, hasRemote: true), phone = Seats(pads: 0, hasKeys: false, hasRemote: false)
        #expect(!tv.isReady && !phone.isReady && tv.words(0) != nil && phone.words(0) == nil)
        (tv.pads, phone.pads) = (1, 1)
        #expect(tv.isReady && tv.player(.remote) == 0 && tv.player(.pad(0)) == 1 && tv.pad(of: 1) == 0)
        #expect(!phone.isReady && phone.player(.touch) == nil && phone.words(1) == nil)
        (tv.pads, phone.pads) = (2, 2)
        #expect(tv.isReady && tv.player(.remote) == nil && phone.isReady && phone.player(.pad(1)) == 1)
    }

    #if !os(visionOS)
    private func play() async -> Play {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        play.meet(controllers: 2)
        return play
    }

    /// Until something is so
    private func wait(_ play: Play, _ frames: Int = 4000, until what: () -> Bool) async throws {
        for _ in 0..<frames where !what() {
            play.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(3))
        }
        #expect(what())
    }

    @Test("From the title to the game for two and back, and nothing of it stays", arguments: Match.Mode.allCases) func pages(_ mode: Match.Mode) async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        #expect(play.choices.map(\.kind).contains(.two))
        play.take(.two)
        #expect(play.page == .two && play.choices.map(\.kind) == [.duel(.together), .duel(.apart), .duel(.score), .world, .back])
        // the world goes round, and the choice stays where it is
        for _ in 0..<3 { play.press(.down) }
        play.press(.left)
        #expect(play.world == 9)
        play.press(.right)
        #expect(play.world == 0 && play.choices[play.choice].kind == .world)

        play.take(.duel(mode))
        try await wait(play) { play.page == .duel && !play.isDark }
        let match = try #require(play.match)
        #expect(match.maze == 1 && match.mode == mode && (play.second != nil || mode == .together))
        // each of them only steers the own snake
        play.press(.left, from: .pad(0))
        play.press(.right, from: .pad(1))
        try await wait(play) { match.heading(of: 0) == .left && match.heading(of: 1) == .right }

        // a controller that is gone stops both of them, until there is another one
        play.meet(controllers: 1)
        #expect(play.page == .paused && play.choices.map(\.kind) == [.goOn, .end])
        play.take(.goOn)
        #expect(play.page == (play.seats.isReady ? .duel : .paused))
        play.meet(controllers: 2)
        if play.page == .paused { play.take(.goOn) }
        #expect(play.page == .duel || play.page == .paused)
        play.pause()
        play.take(.end)
        if mode == .score {
            // nobody has a point, so there is nothing to write
            try await wait(play) { play.page == .won }
            #expect(match.winner == nil && play.choices.map(\.kind) == [.again, .back])
            play.take(.back)
        }
        try await wait(play) { play.page == .title && !play.isDark }
        #expect(play.match == nil && play.climbs.open.isEmpty && play.highScores.entries.isEmpty)

        // and one can play alone again
        play.take(.play)
        try await wait(play) { play.page == .maze && !play.isDark }
        #expect(play.heading == .up)
    }

    #if os(macOS)
    @Test("On one keyboard the arrow keys steer green, and W A S D steer blue") func keyboard() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 640, height: 360), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: GameView().environment(play))
        window.orderBack(nil)
        defer { window.close() }
        func hit(_ code: UInt16, _ text: String) {
            for kind in [NSEvent.EventType.keyDown, .keyUp] {
                let event = NSEvent.keyEvent(
                    with: kind, location: .zero, modifierFlags: code > 100 ? [.numericPad, .function] : [], timestamp: ProcessInfo.processInfo.systemUptime,
                    windowNumber: window.windowNumber, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code)
                if let event { window.sendEvent(event) }
            }
        }
        // the window has no pictures of its own out there, so the time goes on here
        try await wait(play) { play.page == .title && !play.isDark }
        play.meet(controllers: 0)
        play.take(.two)
        play.take(.duel(.apart))
        try await wait(play) { play.page == .duel && !play.isDark }
        let match = try #require(play.match)
        hit(123, "\u{F702}")
        hit(2, "d")
        try await wait(play) { match.heading(of: 0) == .left && match.heading(of: 1) == .right }
        hit(13, "w")
        hit(126, "\u{F700}")
        try await wait(play) { match.heading(of: 0) == .up && match.heading(of: 1) == .up }
        hit(53, "\u{1B}")
        #expect(play.page == .paused)
    }
    #endif

    @Test("Three mazes win. The free part goes round after maze 6, and the same game can begin once more") func whole() async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        let sound = Sound(), match = Race(.together, maze: 6, of: 1...6, seed: 3, stages: [play.stage], sound: sound, controls: play.controls)
        var isOver = false, mazes: Set<Int> = []
        match.pilot = Pilot()
        match.isOver = { isOver = true }
        await match.enter()
        for i in 0..<40000 where !isOver {
            match.frame(1 / 60)
            mazes.insert(match.maze)
            if i % 40 == 0 { try await Task.sleep(for: .milliseconds(1)) }
        }
        let winner = try #require(match.winner)
        #expect(isOver && match.sides[winner].won == 3 && match.sides[1 - winner].won < 3)
        #expect(mazes.isSuperset(of: [6, 1, 2]) && mazes.allSatisfy { 1...6 ~= $0 })
    }

    /// Two climbs without the pages around them, and with what they need to go on
    private func climbers(_ play: Play, mazes: [Int] = [1, 1], of last: Int = Maze.count, steered: [Int] = [0, 1]) async -> Climbers {
        let second = Stage(.blue)
        await second.prepare(like: play.stage)
        let match = Climbers(mazes: mazes, of: last, minute: 1, second: 2, stages: [play.stage, second], sound: Sound(), controls: play.controls)
        match.pilot = Pilot()
        match.steered = steered
        await match.enter()
        return match
    }

    /// Until something is so, for so many seconds at most
    private func run(_ match: Match, _ seconds: Int = 600, until what: () -> Bool) async throws {
        for i in 0..<seconds * 60 where !what() {
            match.frame(1 / 60)
            // the next maze is built in the meantime
            if i % 20 == 0 { try await Task.sleep(for: .milliseconds(1)) }
        }
        #expect(what())
    }

    @Test("Two climb at their own pace, and it goes on until both are out of lives") func climb() async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        let match = await climbers(play, steered: [1])
        var isOver = false, scores: Set<Int> = [], places: Set<[Int]> = []
        match.isOver = { isOver = true }
        // nobody steers green, who loses three lives. Blue does not notice.
        try await run(match) {
            scores.insert(match.numbers[1].lives)
            return match.areOut[0]
        }
        #expect(match.numbers[0].lives == 0 && match.numbers[0].score == 0 && match.banner(for: 0)?.text == "Game over" && match.banner(for: 1)?.text != "Game over")
        #expect(scores == [3] && !match.areOut[1] && !isOver && match.winner == nil)
        // and climbs on alone, into the next maze, while green stays where it was
        try await run(match) {
            places.insert([match.maze(of: 0), match.maze(of: 1)])
            return match.maze(of: 1) == 3
        }
        #expect(places == [[1, 1], [1, 2], [1, 3]] && !isOver && match.numbers[1].lives >= 3 && match.maze == 3)
        #expect(!play.stage.isEmpty && !match.stages[1].isEmpty)
        match.steered = []
        try await run(match) { isOver }
        #expect(match.areOut == [true, true] && match.winner == 1 && match.result(of: 1).score == match.numbers[1].score && match.numbers[1].score > 0)
        #expect(match.result(of: 0).seconds < match.result(of: 1).seconds)
    }

    @Test("After the last maze that is open each goes on in the first one, and after all thirty there is the roof between them", arguments: [6, 30]) func around(_ last: Int) async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        let match = await climbers(play, mazes: [last, 2], of: last, steered: [0])
        var wasDark = false, congratulations = false
        try await run(match) {
            if match.isDark(0), congratulations || match.numbers[0].maze == 1 { wasDark = true }
            if match.banner(for: 0)?.text == "Congratulations" { congratulations = true }
            return match.maze(of: 0) == 1 && match.numbers[0].stage == 2 && !match.isDark(0)
        }
        #expect(wasDark)
        #expect(congratulations == (last == 30))
        try await run(match, 3) { match.numbers[0].time < 0.95 }
        #expect(!play.stage.isEmpty, "the first maze is there again")
        // there it can still be steered
        match.steered = []
        #expect(match.heading(of: 0) == .up)
        match.steer(0, .left)
        try await run(match, 3) { match.heading(of: 0) == .left }
    }

    @Test("Whoever is on the roof when the game is ended stays there") func roof() async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        let match = await climbers(play, mazes: [30, 1], steered: [0])
        var isOver = false
        match.isOver = { isOver = true }
        try await run(match) { match.sights[0].place == .roof }
        try await run(match, 1) { play.stage.shot.eye.y > 5 }
        match.end()
        try await run(match, 10) { isOver }
        // much longer than somebody stays there who does nothing
        for _ in 0..<25 * 60 { match.frame(1 / 60) }
        #expect(match.areOut == [true, true] && match.winner == 0 && match.numbers[0].maze == 30)
        #expect(match.sights[0].place == .roof && match.sights[0].way is Roof && !match.isDark(0))
        #expect(match.banner(for: 0)?.text != "Congratulations")
    }

    @Test("Every apple can be seen, however many there are") func apples() async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        let blocks = try #require(play.stage.blocks)
        var sight = Sight()
        for count in [1, 12, 13, 31, 2] {
            sight.baits = (0..<count).map { Sight.Bait(id: $0, at: Vector(Float($0), 0, 0), age: 1) }
            blocks.draw(sight, for: 1 / 60)
            #expect(blocks.applesShown == count)
        }
    }

    @Test("Who has points can come on the list, with a name or as green and blue") func list() async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        for round in 0..<2 {
            if round == 0 {
                play.take(.two)
                play.take(.duel(.score))
            } else {
                play.take(.again)
            }
            try await wait(play) { play.page == .duel && !play.isDark }
            let match = try #require(play.match as? Climbers)
            #expect(match.numbers.map(\.maze) == [1, 1] && match.numbers.map(\.lives) == [3, 3])
            match.pilot = Pilot()
            try await wait(play, 9000) { match.numbers.allSatisfy { $0.score > 0 } }
            play.pause()
            play.take(.end)
            #expect(play.page == .duel)
            try await wait(play) { play.page == .won }
            #expect(play.mine.count == 2 && play.choices.map(\.kind) == [.again, .names, .back])
            #expect(play.entries.compactMap(\.self).map { id in play.highScores.entries.first { $0.id == id }?.score } == [0, 1].map { match.result(of: $0).score })
            for _ in 0..<60 { play.frame(1 / 60) }
        }
        // the first two were not in the mood to write
        #expect(play.highScores.entries.count == 4 && Set(play.highScores.entries.map(\.name)) == ["", "Green", "Blue"])
        play.take(.names)
        #expect(play.page == .name && play.writer == 0 && play.name == "")
        play.name = "Kari"
        play.finishName()
        #expect(play.page == .name && play.writer == 1 && play.name == "")
        play.finishName()
        #expect(play.page == .scores && play.writer == nil && Set(play.highScores.entries.map(\.name)) == ["Kari", "Green", "Blue"])
        #expect(play.highScores.entries.count { $0.name == "Blue" } == 2 && play.climbs.open.isEmpty)
        for _ in 0..<60 { play.frame(1 / 60) }
        play.press(.select)
        try await wait(play) { play.page == .title && !play.isDark }
        #expect(play.match == nil && play.mine.isEmpty && play.highScores.entries.count == 4)
    }
    #endif
}
