import Foundation
import SnakeByteKit
import Testing
@testable import SnakeByte

/// What the menus offer. There is nothing to set: one camera, and the music that belongs to each part of the way up.
@Suite(.serialized) struct MenuTests {
    @Test("A new player starts with the camera on the tower, and the menus only have what one can do")
    func menus() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        #expect(play.stage.rig.mode == .tower)
        #if os(macOS)
        // two can always play there. A phone and a tablet need two controllers for that.
        #expect(play.choices.map(\.kind) == [.play, .two, .scores] && play.titleLines == 3)
        #else
        #expect(play.choices.map(\.kind) == [.play, .scores] && play.titleLines == 2)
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
    }
}
