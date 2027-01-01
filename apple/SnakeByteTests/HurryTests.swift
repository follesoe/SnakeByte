import Foundation
import SnakeByteKit
import SwiftUI
import Testing
@testable import SnakeByte

/// Hands that are too quick, and an app that is closed at the wrong moment
@Suite(.serialized) struct HurryTests {
    private func play(_ more: [String: String] = [:], shop: Bool = false) async -> Play {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"].merging(more) { $1 }, forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: shop))
        await play.load()
        return play
    }

    /// Until something is so. The mazes are built in the meantime, and that takes real time.
    private func wait(_ play: Play, _ frames: Int = 4000, until what: () -> Bool) async throws {
        for i in 0..<frames where !what() {
            play.frame(1 / 60)
            if play.isDark || i % 4 == 0 { try await Task.sleep(for: .milliseconds(3)) }
        }
        #expect(what())
    }

    private func go(_ play: Play, _ seconds: Double) async throws {
        for i in 0..<Int(seconds * 60) {
            play.frame(1 / 60)
            if i % 4 == 0 { try await Task.sleep(for: .milliseconds(3)) }
        }
    }

    @Test("Whoever presses twice to save the climb only saves it, and it can go on") func twice() async throws {
        let play = await play(["maze": "19", "counts": "YES"])
        try await wait(play) { play.page == .maze && !play.isDark }
        // the snake crawls, and listens to the end of the game at once
        try await wait(play) { play.numbers.time < 1 }
        play.press(.menu)
        #expect(play.choices.map(\.kind) == [.goOn, .later, .end])
        play.press(.down)
        play.press(.select)
        try await go(play, 0.1)
        play.press(.select)
        try await go(play, 5)
        #expect(play.page == .title && play.climbs.open.map(\.maze) == [19] && play.highScores.entries.isEmpty)
        // on the way to a maze nothing else begins
        play.press(.select)
        play.press(.down)
        play.press(.select)
        try await wait(play) { play.page == .maze && !play.isDark }
        try await go(play, 1)
        #expect(play.numbers.maze == 19 && play.climbs.open.count == 1)
    }

    @Test("A climb that was kept on the way into a maze sets off again after the app was closed") func another() async throws {
        let drawer = "test-\(UUID())-", first = await play(["maze": "19", "counts": "YES", "drawer": drawer])
        // it has been open for a while when the climb comes to the entrance
        first.frame(900)
        try await wait(first) { first.page == .maze && !first.isDark }
        first.press(.menu)
        first.take(.later)
        try await wait(first) { first.page == .title && !first.isDark }
        // the clock of the app begins at 0 when it starts again
        let again = await self.play(["drawer": drawer])
        try await wait(again) { again.page == .title && !again.isDark }
        #expect(again.choices[0].title.key.contains("Continue"))
        again.press(.select)
        try await wait(again) { again.page == .maze && !again.isDark }
        try await wait(again, 900) { again.numbers.time < 1 }
    }

    @Test("The line under the cursor can go away when the tower opens") func opened() async throws {
        let play = await play(["shop": "pretend"], shop: true)
        try await wait(play) { !play.isDark && !play.shop.isOpen }
        // the music is the last line, and the tower the one above it
        play.press(.up)
        play.press(.up)
        #expect(play.choices[play.choice].kind == .tower)
        play.press(.down)
        // a parent allows it on another device
        await play.shop.buy()
        #expect(play.shop.isOpen && play.choices.indices.contains(play.choice) && play.choices[play.choice].kind == .music)
        if play.choices.indices.contains(play.choice) { play.press(.down) }
        #expect(play.page == .title)
    }

    @Test("A pause can be seen, also right after a crash") func dark() async throws {
        let play = await play(["maze": "19"])
        try await wait(play) { play.page == .maze && !play.isDark }
        var frames = 0
        while !play.isDark && frames < 1200 { play.frame(1 / 60); frames += 1 }
        #expect(play.isDark && play.page == .maze)
        // while it is dark
        play.press(.menu)
        #expect(play.page == .paused && !play.isDark)
        play.press(.menu)
        try await wait(play) { play.page == .maze && play.numbers.lives == 2 && !play.isDark }
        // and just before that
        for _ in 0..<frames - 12 { play.frame(1 / 60) }
        #expect(!play.isDark)
        play.press(.menu)
        try await go(play, 1)
        #expect(play.page == .paused && !play.isDark)
        play.press(.menu)
        try await wait(play) { play.page == .maze && play.numbers.lives == 1 && !play.isDark }
    }

    @Test("Nobody loses a life because a controller has gone") func gone() async throws {
        let play = await play(["maze": "19"])
        play.meet(controllers: 1)
        try await wait(play) { play.page == .maze && !play.isDark }
        // another one does not disturb
        play.meet(controllers: 2)
        #expect(play.page == .maze)
        play.meet(controllers: 1)
        #expect(play.page == .paused)
    }

    @Test("A game that begins while the player is somewhere else waits for them", arguments: [false, true]) func away(isKept: Bool) async throws {
        let drawer = "test-\(UUID())-"
        if isKept {
            let first = await play(["maze": "19", "counts": "YES", "drawer": drawer])
            try await wait(first) { first.page == .maze && !first.isDark }
            try await wait(first) { first.numbers.time < 1 }
            first.press(.menu)
            first.take(.later)
            try await wait(first) { first.page == .title && !first.isDark }
        }
        let play = await play(["drawer": drawer])
        try await wait(play) { play.page == .title && !play.isDark }
        play.press(.select)
        play.isInFront(false)
        try await wait(play) { play.page == .paused }
        try await go(play, 5)
        #expect(play.page == .paused && !play.isDark && play.numbers.maze == (isKept ? 19 : 1))
        play.isInFront(true)
        play.press(.menu)
        try await go(play, 0.5)
        #expect(play.page == .maze && play.numbers.lives == 3)
    }

    @Test("Game Center only asks something on the title, and not when a maze is on its way") func question() async throws {
        let play = await play()
        try await wait(play) { !play.isDark }
        #expect(play.gameCenter.mayAsk)
        play.take(.scores)
        #expect(!play.gameCenter.mayAsk)
        try await go(play, 0.6)
        play.take(.back)
        try await wait(play) { play.page == .title && !play.isDark }
        #expect(play.gameCenter.mayAsk)
        play.take(.play)
        #expect(play.page == .title && !play.gameCenter.mayAsk)
        try await wait(play) { play.page == .maze && !play.isDark }
        #expect(!play.gameCenter.mayAsk)
    }

    #if DEBUG
    @Test("An achievement comes later when there was no network at first") func trophies() async throws {
        struct NoNetwork: Error {}
        UserDefaults.standard.setVolatileDomain(["pretend": "YES"], forName: UserDefaults.argumentDomain)
        let center = GameCenter()
        var asked = 0, sent: [[String]] = []
        center.load = {
            asked += 1
            if asked == 1 { throw NoNetwork() }
            return []
        }
        center.send = { sent.append($0.map(\.identifier).sorted()) }
        center.enter()
        let trophies = Trophy.earned(maze: 10, stage: 1)
        for _ in 0..<3 {
            center.earn(trophies)
            try await Task.sleep(for: .milliseconds(60))
        }
        // once it knows, each of them is sent once
        #expect(asked == 2 && !trophies.isEmpty && sent == [trophies.map { "no.follesoe.snakesummit." + $0.rawValue }.sorted()])
    }
    #endif

    @Test("A score that did not reach Game Center comes later, also after the app was closed") func unsent() async throws {
        struct NoNetwork: Error {}
        UserDefaults.standard.setVolatileDomain(["drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        var sent: [Int] = [], boards: [[String]] = [], hasNetwork = false
        func center() -> GameCenter {
            let center = GameCenter()
            center.load = { [] }
            center.post = {
                if !hasNetwork { throw NoNetwork() }
                sent.append($0)
                boards.append($1)
            }
            return center
        }
        func rest() async throws { try await Task.sleep(for: .milliseconds(60)) }
        // on a plane: nobody is signed in, and then somebody is, but nothing gets through
        let first = center()
        first.submit(900)
        first.submit(700)
        try await rest()
        first.meet("a")
        first.submit(800)
        try await rest()
        #expect(sent.isEmpty)
        // the next day
        hasNetwork = true
        let next = center()
        next.meet("b")
        try await rest()
        #expect(sent.isEmpty)
        next.meet("a")
        try await rest()
        #expect(sent == [900] && boards == [["no.follesoe.snakesummit.best", "no.follesoe.snakesummit.week"]])
        // once is enough
        next.deliver()
        center().meet("a")
        try await rest()
        #expect(sent == [900])
        hasNetwork = false
        next.submit(100)
        try await rest()
        hasNetwork = true
        next.deliver()
        try await rest()
        #expect(sent == [900, 100])
    }

    @Test("A climb that was kept at the end of the stairs goes on in the next maze by itself") func stairs() async throws {
        let drawer = "test-\(UUID())-", id = UUID()
        var climb = Climb(minute: 3, second: 8), pilot = Pilot(), now = 0.0, climbs = SavedClimbs()
        while !(climb.phase == .leaving && climb.game.isBetweenMazes), now < 400 {
            now += 1 / 60
            climb.frame(now: now)
            pilot.steer(&climb)
        }
        climbs.keep(id, climb, date: .now)
        #expect(climbs.open.map(\.maze) == [2])
        UserDefaults.standard.set(try JSONEncoder().encode(climbs), forKey: drawer + "climbs")
        let play = await play(["drawer": drawer])
        try await wait(play) { play.page == .title && !play.isDark }
        play.take(.climb(id))
        try await wait(play) { play.page == .maze && !play.isDark && play.numbers.maze == 2 }
        #expect(play.banner?.text.key == "Maze 2" || play.banner?.text.key == "Maze %lld")
        #expect(play.banner?.below != .said("Steer to go on"))
        // nobody has to steer for that
        try await wait(play, 600) { play.numbers.time < 1 }
        #expect(play.numbers.maze == 2)
    }

    @Test("The score is on the list as soon as the game is over") func score() async throws {
        let play = await play(["maze": "4", "counts": "YES"])
        play.pilot = Pilot()
        try await wait(play, 9000) { play.numbers.score > 0 }
        play.press(.menu)
        play.take(.end)
        try await wait(play) { play.banner?.text.key == "Game over" }
        #expect(play.page == .maze && play.highScores.entries.map(\.score) == [play.numbers.score])
        let again = Play(shop: Shop(isThere: false))
        #expect(again.highScores.entries.count == 1)
        try await wait(play) { play.page == .result }
        #expect(play.result?.rank == 1 && play.highScores.entries.count == 1)
    }

    #if !os(visionOS)
    @Test("The same holds for two") func scores() async throws {
        let play = await play()
        play.meet(controllers: 2)
        try await wait(play) { !play.isDark }
        play.take(.two)
        play.take(.duel(.score))
        try await wait(play) { play.page == .duel && !play.isDark }
        let match = try #require(play.match as? Climbers)
        match.pilot = Pilot()
        try await wait(play, 9000) { match.numbers.allSatisfy { $0.score > 0 } }
        play.pause()
        play.take(.end)
        try await wait(play) { match.areOut == [true, true] }
        #expect(play.page == .duel && play.highScores.entries.count == 2)
        try await wait(play) { play.page == .won }
        #expect(play.highScores.entries.count == 2 && play.entries.allSatisfy { $0 != nil })
    }

    @Test("A race that begins while the players are somewhere else waits, too") func race() async throws {
        let play = await play()
        play.meet(controllers: 2)
        try await wait(play) { !play.isDark }
        play.take(.two)
        play.take(.duel(.together))
        play.isInFront(false)
        try await wait(play) { play.page == .paused }
        #expect(play.match?.isReady == true && !play.isDark)
        play.isInFront(true)
    }

    @Test("A race does not begin without its controllers") func alone() async throws {
        let play = await play()
        play.meet(controllers: 2)
        try await wait(play) { !play.isDark }
        play.take(.two)
        play.take(.duel(.apart))
        play.meet(controllers: 0)
        try await go(play, 6)
        // on a Mac there are always the keys
        if play.seats.isReady {
            #expect([.duel, .paused].contains(play.page) && play.match != nil)
        } else {
            #expect(play.page == .title && play.match == nil && !play.isDark)
            // and nothing hinders the next game
            play.take(.play)
            try await wait(play) { play.page == .maze && !play.isDark }
        }
    }

    @Test("A race that was left before its maze was there does not come back") func left() async throws {
        let play = await play()
        play.meet(controllers: 2)
        try await wait(play) { !play.isDark }
        play.take(.two)
        for _ in 0..<3 { play.press(.down) }
        for _ in 0..<5 { play.press(.right) }
        play.take(.duel(.together))
        // its maze is still to come
        for _ in 0..<4000 where play.page != .duel {
            play.frame(1 / 60)
            await Task.yield()
        }
        let match = try #require(play.match)
        #expect(!match.isReady)
        play.pause()
        play.take(.end)
        for _ in 0..<30 { play.frame(1 / 60) }
        #expect(play.page == .title && play.match == nil)
        try await go(play, 6)
        #expect(!match.isReady && play.zone == 0 && !play.isDark)
    }
    #endif

    #if os(iOS)
    @Test("The second player can write at once, too") func names() async throws {
        let play = await play()
        play.meet(controllers: 2)
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene), window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: GameView().environment(play))
        window.windowLevel = .alert
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        try await wait(play) { !play.isDark }
        play.take(.two)
        play.take(.duel(.score))
        try await wait(play) { play.page == .duel && !play.isDark }
        let match = try #require(play.match as? Climbers)
        match.pilot = Pilot()
        try await wait(play, 9000) { match.numbers.allSatisfy { $0.score > 0 } }
        play.pause()
        play.take(.end)
        try await wait(play) { play.page == .won }
        try await go(play, 1)
        play.take(.names)

        func field(_ view: UIView) -> UITextField? { view as? UITextField ?? view.subviews.lazy.compactMap(field).first }
        func isWriting() async throws -> Bool {
            for _ in 0..<60 {
                if field(window)?.isFirstResponder == true { return true }
                try await Task.sleep(for: .milliseconds(50))
            }
            return false
        }
        #expect(play.page == .name && play.writer == 0)
        #expect(try await isWriting())
        field(window)?.insertText("A long name")
        // as the return key does
        let first = try #require(field(window))
        _ = first.delegate?.textFieldShouldReturn?(first)
        first.sendActions(for: .editingDidEndOnExit)
        first.resignFirstResponder()
        if play.writer == 0 { play.finishName() }
        try await Task.sleep(for: .milliseconds(700))
        #expect(play.page == .name && play.writer == 1 && play.name == "")
        #expect(try await isWriting())
    }
    #endif
}
