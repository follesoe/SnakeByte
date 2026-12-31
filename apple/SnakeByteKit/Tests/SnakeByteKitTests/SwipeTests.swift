import Testing
import simd
@testable import SnakeByteKit

struct SwipeTests {
    /// What a finger says that goes to these places, one after the other, in steps of 3 points
    private func turns(_ places: [SIMD2<Float>], reach: Float = 14) -> [Direction] {
        var swipe = Swipe(reach: reach), said: [Direction] = []
        for (a, b) in zip(places, places.dropFirst()) {
            let steps = max(1, Int(((b - a) * (b - a)).sum().squareRoot() / 3))
            for i in 0...steps {
                if let direction = swipe.move(to: a + (b - a) * Float(i) / Float(steps)) { said.append(direction) }
            }
        }
        return said
    }

    @Test func aSwipeSteersOnce() {
        #expect(turns([SIMD2(0, 0), SIMD2(200, 10)]) == [.right])
        #expect(turns([SIMD2(0, 0), SIMD2(-9, -150)]) == [.up])
    }

    @Test func aFingerCanGoAroundCornersWithoutLifting() {
        #expect(turns([SIMD2(0, 0), SIMD2(60, 0), SIMD2(60, 60), SIMD2(0, 60), SIMD2(0, 0)]) == [.right, .down, .left, .up])
    }

    @Test func aFingerThatHardlyMovesSaysNothing() {
        #expect(turns([SIMD2(0, 0), SIMD2(8, 5), SIMD2(-4, 6), SIMD2(3, -6)]).isEmpty)
    }

    /// What a hand in the air says that goes to these places, in steps of 3 points
    private func turns(ofHand places: [SIMD3<Float>]) -> [Direction] {
        var swipe = Swipe(reach: 32), said: [Direction] = []
        for (a, b) in zip(places, places.dropFirst()) {
            let steps = max(1, Int(simd_distance(a, b) / 3))
            for i in 0...steps {
                if let direction = swipe.move(to: Swipe.flat(a + (b - a) * Float(i) / Float(steps))) { said.append(direction) }
            }
        }
        return said
    }

    @Test func aHandGoesUpOrAway() {
        #expect(turns(ofHand: [.zero, SIMD3(0, -60, 0)]) == [.up] && turns(ofHand: [.zero, SIMD3(0, 0, -60)]) == [.up])
        #expect(turns(ofHand: [.zero, SIMD3(0, 60, 0)]) == [.down] && turns(ofHand: [.zero, SIMD3(0, 0, 60)]) == [.down])
        #expect(turns(ofHand: [.zero, SIMD3(-60, 0, 0)]) == [.left])
    }

    @Test func aHandThatGoesBothWaysDoesNotJump() {
        // up, and then towards the player: that is down as soon as it has come as far as a turn takes
        #expect(turns(ofHand: [.zero, SIMD3(0, -100, 0), SIMD3(0, -100, 40)]) == [.up, .down])
        // as much nearer as it rises is neither
        #expect(turns(ofHand: [.zero, SIMD3(0, -60, 61)]).isEmpty)
    }

    /// Straight between two sides it is not clear yet, but a little later it is.
    @Test func aSlantingSwipeWaitsUntilItIsClear() {
        #expect(turns([SIMD2(0, 0), SIMD2(30, 30)]).isEmpty)
        #expect(turns([SIMD2(0, 0), SIMD2(12, 12), SIMD2(60, 14)]) == [.right])
    }

    /// What a finger says to a snake that goes this way, and turns when it is told to
    private func turns(_ places: [SIMD2<Float>], of snake: Direction) -> [Direction] {
        var swipe = Swipe(reach: 8, again: 14), said: [Direction] = [], heading = snake
        for place in places {
            guard let direction = swipe.move(to: place, heading: heading), Key(direction).steers(heading) != heading else { continue }
            said.append(direction)
            heading = direction
        }
        return said
    }

    /// From one place to the next in steps of 2 points
    private func line(_ places: SIMD2<Float>...) -> [SIMD2<Float>] {
        zip(places, places.dropFirst()).flatMap { a, b in
            let steps = Int(simd_distance(a, b) / 2)
            return (0...steps).map { a + (b - a) * Float($0) / Float(steps) }
        }
    }

    /// The snake goes up, so all that is not nearly up or down is a turn, and only one.
    @Test(arguments: Array(stride(from: 0, to: 360, by: 3))) func aSlantingSwipeIsATurnToTheSide(degrees: Int) {
        let angle = Float(degrees) * .pi / 180, way = SIMD2(cos(angle), sin(angle))
        let said = turns(line(.zero, 150 * way), of: .up)
        if abs(way.x) > 0.62 * abs(way.y) {
            #expect(said == [way.x > 0 ? .right : .left])
        } else if abs(way.x) < 0.58 * abs(way.y) {
            #expect(said.isEmpty)
        }
    }

    @Test func eightPointsAreEnough() {
        #expect(turns([.zero, SIMD2(8, 0)], of: .up) == [.right])
        #expect(turns([.zero, SIMD2(-2, 8)], of: .left) == [.down])
        #expect(turns([.zero, SIMD2(7, 3)], of: .up).isEmpty)
    }

    /// A thumb turns around its joint, about 6 cm away.
    @Test(arguments: [Float(-1), 1]) func theArcOfAThumbIsOneTurn(side: Float) {
        for start in stride(from: Float(-0.35), through: 0.1, by: 0.05) {
            let arc = stride(from: Float(0), through: 0.3, by: 0.006).map { 360 * SIMD2(side * sin(start + $0), 1 - cos(start + $0)) }
            #expect(turns(arc, of: .up) == [side > 0 ? .right : .left], "from \(start)")
        }
    }

    @Test func aFingerThatStaysOnTheGlassStillGoesAroundCorners() {
        let square = line(.zero, SIMD2(60, 0), SIMD2(60, 60), SIMD2(0, 60), .zero)
        #expect(turns(square, of: .up) == [.right, .down, .left, .up])
        // also when it began slanting
        #expect(turns(line(.zero, SIMD2(40, -30), SIMD2(40, 50)), of: .up) == [.right, .down])
    }

    /// Nobody says when the system takes a finger away, for example for Control Center.
    @Test func aFingerThatWasTakenAwayIsForgotten() {
        var swipe = Swipe(reach: 8, again: 14)
        let first = SIMD2<Float>(300, 100), next = SIMD2<Float>(80, 120)
        #expect(swipe.move(to: first, since: first, heading: .left) == nil)
        #expect(swipe.move(to: SIMD2(300, 130), since: first, heading: .left) == .down)
        // the next one is far away, and has gone nowhere yet
        #expect(swipe.move(to: next, since: next, heading: .down) == nil && !swipe.hasSpoken)
        #expect(swipe.move(to: SIMD2(80, 122), since: next, heading: .down) == nil)
        // and the same way counts again
        #expect(swipe.move(to: SIMD2(80, 132), since: next, heading: .left) == .down)
    }

    @Test func afterLiftingTheSameWayCountsAgain() {
        var swipe = Swipe(reach: 14)
        _ = swipe.move(to: .zero)
        #expect(swipe.move(to: SIMD2(20, 0)) == .right)
        #expect(swipe.move(to: SIMD2(40, 0)) == nil)
        swipe.lift()
        _ = swipe.move(to: .zero)
        #expect(swipe.move(to: SIMD2(20, 0)) == .right)
    }
}
