import Testing
import simd
@testable import SnakeByteKit

/// What the remote of an Apple TV says of a thumb, about 90 times a second
struct ThumbTests {
    typealias Place = SIMD2<Float>
    typealias Stroke = (to: Place, seconds: Double)

    /// A thumb on the remote, and a snake that turns when it is told to
    private struct Player {
        var thumb = Thumb(), heading: Direction, turns: [Direction] = []
        private var time = 0.0, place = Place.zero

        init(_ heading: Direction) { self.heading = heading }

        mutating func say(_ direction: Direction?) {
            guard let direction, Key(direction).steers(heading) != heading else { return }
            turns.append(direction)
            heading = direction
        }

        mutating func at(_ place: Place) {
            time += 1 / 90.0
            self.place = place
            say(thumb.move(to: place, at: time, heading: heading))
        }

        mutating func go(_ strokes: Stroke...) {
            for (to, seconds) in strokes {
                let from = place, steps = max(1, Int(seconds * 90))
                for i in 1...steps { at(from + (to - from) * Float(i) / Float(steps)) }
            }
        }

        mutating func rest(_ seconds: Double) { time += seconds }
        mutating func lift() { at(.zero) }

        mutating func ring(_ x: Float, _ y: Float) {
            thumb.press(true)
            say(thumb.ring(x, y, at: time, heading: heading))
            time += 0.1
            say(thumb.ring(0, 0, at: time, heading: heading))
            thumb.press(false)
        }
    }

    /// Always the same ones, so that a test that fails does it again
    private struct Dice: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        mutating func number(_ a: Float, _ b: Float) -> Float { .random(in: a...b, using: &self) }
        /// Somewhere around the middle
        mutating func middle(_ far: Float = 0.25) -> Place { Place(number(-far, far), number(-far, far)) }
        /// Near the edge on this side, a little askew
        mutating func edge(_ direction: Direction) -> Place {
            let way = ThumbTests.way(direction)
            return way * number(0.6, 0.9) + Place(way.y, way.x) * number(-0.2, 0.2)
        }
    }

    private static func way(_ direction: Direction) -> Place {
        switch direction {
        case .up: Place(0, 1)
        case .down: Place(0, -1)
        case .left: Place(-1, 0)
        case .right: Place(1, 0)
        }
    }

    /// All ways that a snake can turn, many times
    private func always(_ seed: UInt64, _ test: (Direction, Direction, inout Dice) -> Void) {
        var dice = Dice(state: seed)
        for _ in 0..<500 {
            for (heading, turn) in [(Direction.up, Direction.left), (.up, .right), (.down, .left), (.down, .right), (.left, .up), (.left, .down), (.right, .up), (.right, .down)] {
                test(heading, turn, &dice)
            }
        }
    }

    @Test func aSwipeIsOneTurn() {
        always(1) { heading, turn, dice in
            var player = Player(heading)
            player.go((dice.middle(), 0), (dice.edge(turn), Double(dice.number(0.07, 0.3))))
            player.lift()
            #expect(player.turns == [turn])
        }
    }

    /// A short one is enough, and says it before the thumb stops.
    @Test func aShortSwipeIsEnough() {
        var player = Player(.up)
        player.go((Place(0.1, 0.1), 0), (Place(0.45, 0.15), 0.08))
        #expect(player.turns == [.right])
    }

    @Test func aRestingThumbSaysNothing() {
        always(2) { heading, _, dice in
            var player = Player(heading)
            player.go((dice.middle(0.5), 0), (dice.middle(0.6), 1.5), (dice.middle(0.6), 1.5))
            #expect(player.turns.isEmpty)
        }
    }

    @Test func aRestDoesNotSpoilTheNextSwipe() {
        always(3) { heading, turn, dice in
            var player = Player(heading)
            player.go((dice.middle(), 0), (dice.middle(), 1))
            player.rest(3)
            player.go((dice.edge(turn), 0.12))
            #expect(player.turns == [turn])
        }
    }

    @Test func theWayBackSaysNothing() {
        always(4) { heading, turn, dice in
            var player = Player(heading)
            player.go((dice.middle(), 0), (dice.edge(turn), 0.12), (dice.middle(0.3), Double(dice.number(0.1, 0.4))))
            #expect(player.turns == [turn])
        }
    }

    /// Some that go very much askew can be taken for the way back.
    @Test func swipesWithoutLiftingAreHeard() {
        var all = 0, wrong = 0
        always(5) { heading, turn, dice in
            var player = Player(heading), wanted: [Direction] = []
            player.go((dice.middle(), 0))
            for next in [turn, heading, turn, heading.opposite, turn.opposite] {
                player.go((dice.edge(next), 0.12), (dice.middle(), 0.2))
                wanted.append(next)
            }
            all += 1
            if player.turns != wanted { wrong += 1 }
        }
        #expect(wrong * 50 < all, "\(wrong) of \(all)")
    }

    /// The turn was forgotten because no opening came. The same swipe has to count again.
    @Test func theSameSwipeCountsAgainAfterTheWayBack() {
        var thumb = Thumb(), said: [Direction] = [], time = 0.0
        for x in [Float(0.1), 0.3, 0.5, 0.7, 0.9, 0.7, 0.5, 0.3, 0.1, 0.3, 0.5, 0.7, 0.9] {
            time += 0.02
            if let direction = thumb.move(to: Place(x, 0.1), at: time, heading: .up) { said.append(direction) }
        }
        #expect(said == [.right, .right])
    }

    @Test func aThumbCanGoAroundCorners() {
        var player = Player(.up)
        player.go((Place(-0.7, -0.6), 0), (Place(0.6, -0.6), 0.2), (Place(0.6, 0.7), 0.2), (Place(-0.7, 0.7), 0.2))
        #expect(player.turns == [.right, .up, .left])
    }

    /// Should the two numbers of a place come one after the other, when the thumb is lifted or comes down
    @Test func halfAPlaceIsNoWay() {
        always(6) { heading, turn, dice in
            for isFirst in [true, false] {
                var player = Player(heading)
                let from = dice.middle(0.5) + Place(0.01, 0.01), to = dice.edge(turn)
                player.at(isFirst ? Place(from.x, 0) : Place(0, from.y))
                player.go((from, 0), (from + 0.02, 0.1))
                #expect(player.turns.isEmpty)
                player.go((to, 0.12))
                player.at(isFirst ? Place(to.x, 0) : Place(0, to.y))
                player.lift()
                #expect(player.turns.count <= 1)
            }
        }
    }

    @Test func theRingTurnsOnceForEachPress() {
        always(7) { heading, turn, dice in
            var player = Player(heading)
            let side = Self.way(turn), other = Self.way(heading)
            player.go((dice.edge(turn), 0))
            player.ring(side.x, side.y)
            // the thumb goes over to the next side
            player.go((dice.edge(heading), 0.15))
            player.ring(other.x, other.y)
            player.go((dice.middle(), 0.2))
            #expect(player.turns == [turn, heading])
        }
    }

    @Test func betweenTwoSidesOfTheRingItIsTheTurn() {
        var player = Player(.up)
        player.ring(1, 1)
        #expect(player.turns == [.right])
        player.ring(1, 1)
        #expect(player.turns == [.right, .up])
    }

    /// Presses of a real thumb in a hurry: when each side went down and up again, in milliseconds
    @Test(arguments: [
        // both sides nearly at once, while the snake goes up
        (Direction.up, [(0, 0, 1), (18, -1, 1), (100, -1, 0), (135, 0, 0)], [Direction.left]),
        // on to the next side without letting go
        (.left, [(0, 0, -1), (75, -1, -1), (99, -1, 0), (105, 0, 0)], [.down, .left]),
        (.right, [(0, 0, 1), (97, 1, 1), (105, 1, 0), (198, 0, 0)], [.up, .right]),
        (.right, [(0, 0, 1), (133, 1, 1), (151, 1, 0), (291, 0, 0)], [.up, .right]),
        (.left, [(0, 0, 1), (95, -1, 1), (105, -1, 0), (195, 0, 0)], [.up, .left]),
        // a slip: it went left after that
        (.left, [(0, 0, 1), (59, 1, 1), (107, 1, 0), (138, 0, 0), (436, -1, 0), (586, 0, 0)], [.up, .left]),
        // the shortest time between two presses
        (.up, [(0, 1, 0), (72, 0, 0), (86, 0, -1), (180, 0, 0)], [.right, .down]),
    ] as [(Direction, [(Int, Float, Float)], [Direction])])
    func realPresses(heading: Direction, events: [(Int, Float, Float)], turns: [Direction]) {
        var player = Player(heading)
        for (time, x, y) in events { player.say(player.thumb.ring(x, y, at: Double(time) / 1000, heading: player.heading)) }
        #expect(player.turns == turns)
    }

    @Test func allAroundTheRingWithoutLettingGo() {
        var player = Player(.up)
        for (i, (x, y)) in [(1, 0), (1, -1), (0, -1), (-1, -1), (-1, 0), (-1, 1), (0, 1)].enumerated() {
            player.say(player.thumb.ring(Float(x), Float(y), at: Double(i) * 0.1, heading: player.heading))
        }
        #expect(player.turns == [.right, .down, .left, .up])
    }

    @Test func onlyTheMiddleChooses() {
        var thumb = Thumb()
        func chooses(_ isDown: Bool) -> Bool { thumb.press(isDown) }
        func ring(_ x: Float, _ y: Float) { _ = thumb.ring(x, y, at: 1) }
        #expect(!chooses(true))
        #expect(chooses(false))
        // the button of the pad always speaks first
        #expect(!chooses(true))
        ring(0, -1)
        #expect(!chooses(false))
        ring(0, 0)
        #expect(!chooses(true))
        #expect(chooses(false))
        // and if it did not
        ring(1, 0)
        #expect(!chooses(true))
        ring(0, 0)
        #expect(!chooses(false))
        // a thumb that slides from the middle to a side, and one that was never down
        #expect(!chooses(true))
        ring(0, 1)
        ring(0, 0)
        #expect(!chooses(false))
        #expect(!chooses(false))
    }

    @Test func aThumbThatPressesDoesNotSwipe() {
        var player = Player(.up)
        player.go((Place(0.1, 0.1), 0))
        player.thumb.press(true)
        player.go((Place(0.6, 0.2), 0.1))
        player.thumb.press(false)
        player.go((Place(0.65, 0.25), 0.1))
        #expect(player.turns.isEmpty)
    }
}
