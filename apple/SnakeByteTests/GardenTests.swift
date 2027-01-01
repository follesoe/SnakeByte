import Foundation
import SnakeByteKit
import Testing
@testable import SnakeByte

/// What is above and below the maze on a phone that is held upright
@Suite(.serialized) @MainActor struct GardenTests {
    private let upright: (aspect: CGFloat, covered: Cover) = (0.46, Cover(top: 0.15, bottom: 0.05)), flat: (aspect: CGFloat, covered: Cover) = (2.17, Cover())

    @Test("A phone that is turned while the game gets ready has the right surroundings") func turned() async throws {
        for (first, then) in [(flat, upright), (upright, flat)] {
            let stage = Stage()
            stage.fit(aspect: first.aspect, first.covered)
            let ready = Task { await stage.prepare() }
            // it has begun, and waits for the first parts of the world
            try await Task.sleep(for: .milliseconds(5))
            try #require(stage.blocks == nil)
            stage.fit(aspect: then.aspect, then.covered)
            await ready.value
            #expect(stage.blocks?.hasGardens == (then.aspect < 1))
        }
    }

    @Test("The garden above becomes the next maze, but above the roof there is none") func roof() async throws {
        let stage = Stage()
        stage.fit(aspect: upright.aspect, upright.covered)
        await stage.prepare()
        let blocks = try #require(stage.blocks)
        for maze in [30, 31, 1] { await blocks.build(maze: maze) }
        blocks.show(maze: 30, climbing: false)
        #expect(!blocks.isTurning)
        blocks.show(maze: 31, climbing: true)
        #expect(blocks.isTurning)
        await blocks.build(maze: 1)
        blocks.show(maze: 1, climbing: true)
        #expect(!blocks.isTurning && !blocks.isEmpty)
    }
}
