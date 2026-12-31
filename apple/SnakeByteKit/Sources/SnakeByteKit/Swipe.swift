import simd

/// A finger that goes over the glass. It steers as soon as it is clear where it goes, and again whenever it takes another
/// way, without being lifted.
public struct Swipe: Sendable {
    /// How far it has to go for its first word, and for each one after that
    let reach: Float, again: Float
    private var from: SIMD2<Float>?
    /// Where this finger came down
    private var origin: SIMD2<Float>?
    private var last: Direction?
    /// Where the finger went, if that was only a turn because the snake can't do anything else.
    private var slant: SIMD2<Float>?

    public init(reach: Float, again: Float? = nil) {
        self.reach = reach
        self.again = again ?? reach
    }

    /// A hand in the air, on the plane of the maze: away from the player is up, and so is up. Both count together, so that nothing
    /// jumps when a hand goes both ways.
    public static func flat(_ hand: SIMD3<Float>) -> SIMD2<Float> { SIMD2(hand.x, hand.y + hand.z) }

    /// The finger has said something since it came down.
    public var hasSpoken: Bool { last != nil }

    /// x goes to the right, and y down. A snake can only turn to its sides, so with its `heading` the first word of a finger is
    /// understood sooner: a slanting one means the turn. When the system takes a finger away, nobody says so. The next one has come
    /// down somewhere else, and begins anew.
    public mutating func move(to place: SIMD2<Float>, since origin: SIMD2<Float>? = nil, heading: Direction? = nil) -> Direction? {
        if origin != self.origin {
            lift()
            self.origin = origin
        }
        guard let start = from else {
            from = place
            return nil
        }
        let way = place - start, far = simd_abs(way)
        guard max(far.x, far.y) >= (hasSpoken ? again : reach) else { return nil }
        let toSide: Direction = way.x > 0 ? .right : .left, upOrDown: Direction = way.y > 0 ? .down : .up
        var direction = max(far.x, far.y) > 1.25 * min(far.x, far.y) ? (far.x > far.y ? toSide : upOrDown) : nil

        if hasSpoken {
            // the same slanting way is no second turn
            if let slant, simd_dot(simd_normalize(way), slant) > 0.77 {
                from = place
                return nil
            }
        } else if let heading {
            let isUpright = heading == .up || heading == .down
            let turn = isUpright ? toSide : upOrDown
            if turn != direction, isUpright ? far.x >= 0.6 * far.y : far.y >= 0.6 * far.x {
                direction = turn
                slant = simd_normalize(way)
            }
        }
        guard let direction else { return nil }
        from = place
        guard direction != last else { return nil }
        last = direction
        return direction
    }

    public mutating func lift() {
        from = nil
        origin = nil
        last = nil
        slant = nil
    }
}
