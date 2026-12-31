import Testing
@testable import SnakeByteKit

/// Thumbs on a game controller
struct CrossTests {
    /// What a snake does that is told so, by a thumb that has these sides down at these times
    private func turns(_ heading: Direction, _ thumb: [(at: Double, x: Float, y: Float)]) -> [Direction] {
        var cross = Cross(), heading = heading, turns: [Direction] = []
        for (time, x, y) in thumb {
            guard let direction = cross.press(x, y, at: time, heading: heading), Key(direction).steers(heading) != heading else { continue }
            heading = direction
            turns.append(direction)
        }
        return turns
    }

    @Test func aRollCountsBeforeTheFirstSideIsLetGo() {
        // up, around and down again without lifting the thumb
        #expect(turns(.up, [(0, 0, 1), (1, 1, 1), (1.1, 1, 0), (1.12, 1, -1)]) == [.right, .down])
        #expect(turns(.up, [(0, 0, 1), (1, 1, 1)]) == [.right])
        #expect(turns(.left, [(0, -1, 0), (1, -1, -1), (1.08, 0, -1), (1.2, 1, -1)]) == [.down, .right])
    }

    @Test func aThumbBetweenTwoSidesMeansTheTurn() {
        #expect(turns(.up, [(0, 1, 1), (0.2, 0, 0)]) == [.right])
        #expect(turns(.right, [(0, 1, 1), (0.2, 0, 0)]) == [.up])
        // the wrong one comes a moment later, and is gone again
        #expect(turns(.up, [(0, 1, 0), (0.02, 1, -1), (0.1, 1, 0), (0.12, 0, 0)]) == [.right])
        // or it was there a moment before
        #expect(turns(.up, [(0, 0, 1), (0.02, 1, 1), (0.1, 0, 0)]) == [.right])
    }

    @Test func aVeryQuickRollIsStillTwoTurns() {
        #expect(turns(.up, [(0, 1, 0), (0.03, 1, -1), (0.07, 0, -1), (0.1, 0, 0)]) == [.right, .down])
    }

    @Test func aSideThatStaysDownSaysNothingAgain() {
        #expect(turns(.up, [(0, 1, 0), (0.5, 0.9, 0), (0.8, 0.8, 0.1), (1, 0, 0)]) == [.right])
        var cross = Cross()
        #expect(cross.press(0, 1, at: 0) == .up && cross.press(0, 1, at: 1) == nil && cross.isDown)
        #expect(cross.press(0, 0, at: 2) == nil && !cross.isDown && cross.press(0, 1, at: 3) == .up)
    }

    @Test func inAMenuTwoSidesAtOnceSayNothing() {
        var cross = Cross()
        #expect(cross.press(1, 1, at: 0) == nil)
    }
}
