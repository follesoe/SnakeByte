import Foundation
import SnakeByteKit
import Testing
@testable import SnakeByte

/// A whole game without a window, until nobody steers any more
@Suite(.serialized) struct EndTests {
    @Test("After the last life the player sees how it went, and gets back to the title")
    func end() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-", "maze": "19", "counts": "YES"], forName: UserDefaults.argumentDomain)
        let game = Play(shop: Shop(isThere: false))
        await game.load()

        /// Whether it comes to that, and how long the longest darkness was on the way, in pictures
        func play(until what: () -> Bool) async throws -> (came: Bool, dark: Int) {
            var dark = 0, longest = 0
            for i in 0..<4000 {
                if what() { return (true, longest) }
                game.frame(1 / 60)
                // the mazes are built in the meantime, and that takes real time
                if game.isDark { try await Task.sleep(for: .milliseconds(4)) } else if i % 4 == 0 { try await Task.sleep(for: .milliseconds(1)) }
                dark = game.isDark ? dark + 1 : 0
                longest = max(longest, dark)
            }
            return (false, longest)
        }

        #expect(try await play { game.page == .maze && !game.isDark }.came)
        let over = try await play { game.banner?.text == "Game over" }
        #expect(over.came && over.dark < 60 && game.numbers.lives == 0)
        #expect(!game.isDark)
        let told = try await play { game.page == .result }
        #expect(told.came && told.dark == 0)
        for _ in 0..<120 { game.frame(1 / 60) }
        #expect(!game.isDark)
        // no apple was eaten, so there is no place on the list for it
        #expect(game.result?.score == 0 && game.result?.entry == nil)
        game.press(.select)
        #expect(try await play { game.page == .title && !game.isDark }.came)
    }
}
