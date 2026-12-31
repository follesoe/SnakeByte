import Foundation
import SnakeByteKit
import Testing
@testable import SnakeByte

/// A turn that comes a little too early or too late still counts. How much is tested in the package, and here that it holds for
/// everything that steers.
@Suite(.serialized) struct SteeringTests {
    enum Way: CaseIterable {
        case swipe, press, systemMove
    }

    @Test("Beside the gate post a turn waits for the first cell", arguments: Way.allCases) func gate(_ way: Way) async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        #expect(play.heading == nil, "in a menu there is no snake to turn")
        play.press(.select)
        for _ in 0..<4000 where play.page != .maze || play.isDark {
            play.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(3))
        }
        #expect(play.page == .maze && play.heading == .up && play.numbers.lives == 3)

        switch way {
        case .swipe: play.swipe(.left)
        case .press: play.controls.press(.left, .arrows)
        case .systemMove: play.move(.left)
        }
        #expect(play.heading == .up)
        for _ in 0..<90 where play.heading == .up { play.frame(1 / 60) }
        #expect(play.heading == .left && play.numbers.lives == 3)
    }

    /// The time goes on for so long, and in a maze the snake goes around in circles.
    private func go(_ play: Play, _ seconds: Double, around: Bool = false) {
        for frame in 0..<Int(seconds * 60) {
            if around, frame % 30 == 0 { play.swipe([.left, .up, .right, .down][frame / 30 % 4]) }
            play.frame(1 / 60)
        }
    }

    @Test("Who swipes on the remote and never presses its ring is told about it, and nobody else") func ring() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        play.controls.swiped()
        go(play, 0.8)
        #expect(play.banner == nil, "in the menus swipes are fine")
        play.press(.select)
        for _ in 0..<4000 where play.page != .maze || play.isDark {
            play.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(3))
        }
        play.controls.swiped()
        go(play, 0.4)
        #expect(play.banner?.text.key != "Press the ring", "the press may still come")
        go(play, 0.3)
        #expect(play.banner?.text.key == "Press the ring" && play.banner?.seconds != 0)
        #expect(play.heading == .up)
        // a second one while it can be read changes nothing
        let id = play.banner?.id
        play.controls.swiped()
        go(play, 0.7, around: true)
        #expect(play.banner?.id == id && play.banner?.seconds != 0)
        go(play, 2, around: true)
        #expect(play.banner?.id == id && play.banner?.seconds == 0)

        // a swipe on the way to the ring
        play.controls.swiped()
        go(play, 0.2)
        play.press(.left, from: .remote)
        go(play, 0.8, around: true)
        play.controls.swiped()
        go(play, 0.8, around: true)
        #expect(play.banner?.id == id && play.banner?.seconds == 0)
        #expect(play.page == .maze && play.numbers.lives == 3)
    }

    @Test("The middle of the remote chooses, once, and only on the page where it was pressed") func center() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false))
        await play.load()
        go(play, 1)
        #expect(play.page == .title)
        // it goes up, but went down somewhere else
        play.controls.center(false)
        #expect(play.page == .title)
        // down to the high scores, and there
        while play.choices[play.choice].title != "High scores" { play.press(.down, from: .remote) }
        play.controls.center(true)
        #expect(play.page == .title)
        play.controls.center(false)
        #expect(play.page == .scores)
        go(play, 1)
        play.controls.center(true)
        play.controls.center(false)
        #expect(play.page == .title)
        // a question of the system lies over the game
        play.isInFront(false)
        play.controls.center(true)
        play.controls.center(false)
        play.isInFront(true)
        #expect(play.page == .title)
        // and what the system takes for a tap still counts where the controls know of no remote
        while play.choices[play.choice].title != "High scores" { play.press(.down, from: .remote) }
        play.select()
        #expect(play.page == .scores)
    }
}
