import Foundation
import SnakeByteKit
import Testing
@testable import SnakeByte

/// What the menus offer. There is one camera, and the music that belongs to each part of the way up, which one can only turn off.
@Suite(.serialized) struct MenuTests {
    @Test("A new player starts with the camera on the tower, and the menus only have what one can do")
    func menus() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        #expect(play.stage.rig.mode == .tower)
        #if os(macOS)
        // two can always play there. A phone and a tablet need two controllers for that.
        #expect(play.choices.map(\.kind) == [.play, .two, .scores, .help, .music] && play.titleLines == 5)
        #else
        #expect(play.choices.map(\.kind) == [.play, .scores, .help, .music] && play.titleLines == 4)
        #endif

        play.press(.select)
        for _ in 0..<4000 where play.page != .maze || play.isDark {
            play.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(3))
        }
        play.press(.menu)
        #expect(play.page == .paused)
        #expect(play.choices.first?.kind == .goOn && play.choices.last?.kind == .end && play.choices.count <= 3)
    }

    @Test("How to play is on the title, and every way out of it leads back there") func help() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        func open() async throws {
            for _ in play.choices where play.choices[play.choice].kind != .help { play.press(.down) }
            play.press(.select)
            try await turn(to: .help)
        }
        func turn(to page: Play.Page) async throws {
            for _ in 0..<600 where play.page != page || play.isDark {
                play.frame(1 / 60)
                try await Task.sleep(for: .milliseconds(1))
            }
            #expect(play.page == page && !play.isDark)
        }
        for way in [Press.select, .back, .menu] {
            try await open()
            play.press(way)
            try await turn(to: .title)
            // now one wants to try it
            #expect(play.choices[play.choice].kind == .play)
        }
        // steering only goes from one button to the other
        try await open()
        for press in [Press.left, .right, .up, .down] { play.press(press) }
        #expect(play.page == .help && play.choices[play.choice].kind == .back)
        // a controller shows itself as soon as it is there, and a simulator can have one of its own
        play.meet(controllers: 0)
        let before = play.hands
        play.meet(controllers: 1)
        #expect(play.hands == .controller && before != .controller)
    }

    @Test("What the game knows about the player is beside the way back from How to play, and leads back there") func privacy() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        play.take(.help)
        for way in [Press.select, .back, .menu] {
            #expect(play.page == .help && play.choices[play.choice].kind == .back)
            play.press(.right)
            #expect(play.choices[play.choice].kind == .privacy)
            play.press(.select)
            #expect(play.page == .privacy && play.choices[play.choice].kind == .back)
            play.press(way)
        }
        #expect(play.page == .help)
        #if os(tvOS)
        #expect(!Play.privacyChoices.contains { $0.kind == .web })
        #else
        #expect(Play.privacyChoices.contains { $0.kind == .web })
        #endif
        #expect(PrivacyView.web.scheme == "https")
    }

    @Test("Apple does not have to ask about encryption with every version: there is only that of the system") func encryption() {
        #expect(Bundle.main.object(forInfoDictionaryKey: "ITSAppUsesNonExemptEncryption") as? Bool == false)
    }

    @Test("The music can be turned off, and stays off for the next time") func music() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        #expect(play.hasMusic && play.sound.hasMusic && play.sound.tune == .title)
        play.press(.up)
        #expect(play.choices[play.choice].kind == .music)
        let on = play.choices[play.choice].value
        play.press(.select)
        #expect(!play.hasMusic && !play.sound.hasMusic && play.page == .title && play.choices[play.choice].value != on)
        // it is only quiet: the effects still need to know the key
        #expect(play.sound.tune == .title)
        let next = Play(shop: Shop(isThere: false))
        #expect(!next.hasMusic && !next.sound.hasMusic)
        play.press(.left)
        #expect(play.hasMusic && play.sound.hasMusic)
        play.press(.right)
        #expect(!play.hasMusic)
    }

    @Test("When somebody plays music of their own, the game only keeps to its effects, and goes on afterwards") func others() {
        let sound = Sound()
        sound.play(.volcano)
        sound.hear(others: true)
        #expect(sound.othersPlay && sound.tune == .volcano)
        sound.play(.island)
        sound.hear(others: false)
        #expect(!sound.othersPlay && sound.tune == .island)
    }

    @Test("Above the last maze there is the roof, and from there it goes on in the first maze, which is there again") func roof() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-", "maze": "30"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        play.pilot = Pilot()
        /// A maze takes some real time to build, and a climb goes much faster here than that.
        func run(_ seconds: Int, resting: Int, until what: () -> Bool) async throws {
            for i in 0..<seconds * 60 where !what() {
                play.frame(1 / 60)
                if i % resting == 0 { try await Task.sleep(for: .milliseconds(2)) }
            }
        }
        try await run(900, resting: 20) { play.page == .roof || play.page == .result }
        #expect(play.page == .roof)
        try await run(20, resting: 4) { play.roofWords == 2 }
        #expect(play.roofWords == 2)
        play.press(.select)
        try await run(20, resting: 1) { play.page == .maze && !play.isDark }
        #expect(play.page == .maze && !play.isDark)
        #expect(play.numbers.maze == 1 && play.numbers.stage == 2 && !play.stage.isEmpty)
        // from now on there is a stage to tell
        #expect(play.numbers.hasStages && play.banner?.below?.text(in: Locale(identifier: "en")) == "Stage 2")
    }

    @Test("Nobody hears of stages on the first way up, neither beside the maze nor on the list of climbs") func stages() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-", "maze": "4"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        for _ in 0..<4000 where play.page != .maze || play.isDark {
            play.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(3))
        }
        #expect(play.numbers.stage == 1 && !play.numbers.hasStages)
        #expect(play.banner?.text.key == "Maze %lld" && play.banner?.below == nil)

        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-", "page": "climbs"], forName: UserDefaults.argumentDomain)
        let list = Play(shop: Shop(isThere: false))
        await list.load()
        for _ in 0..<4000 where list.page != .climbs {
            list.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(3))
        }
        let entries = list.climbs.open
        #expect(entries.count == 3 && entries.allSatisfy { $0.stage == 1 })
        #expect(list.choices.dropLast().map(\.value) == entries.map { .asItIs(String($0.score)) })
    }
}
