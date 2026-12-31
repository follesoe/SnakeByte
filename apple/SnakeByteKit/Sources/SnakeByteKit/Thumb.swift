import simd

/// The thumb on the remote of an Apple TV.
///
/// The ring of the remote steers. The older remote has none, and there the thumb swipes. But it mostly stays on the pad: it rests
/// between two swipes, wanders a little, and slides back without being lifted. So only a quick way counts, the way back does not,
/// and nothing does while it presses.
///
/// Places go from -1 to 1, with x to the right and y up, and are both 0 when there is no thumb.
public struct Thumb: Sendable {
    /// How far it has to go for a word, and for one more in the same swipe
    static let reach: Float = 0.3, again: Float = 0.45
    /// In so many seconds. A slow swipe takes half a second from one side of the pad to the other.
    static let quick = 0.3
    /// The way back can be about 50 degrees askew. With more, askew swipes would be taken for it.
    static let opposite: Float = 0.6
    /// So many seconds after a side of the ring, the one beside it only went down by mistake. In a recorded game that took up to
    /// 0.06 seconds, and what was meant at least 0.075.
    static let slip = 0.07

    /// Where it was lately, and where it was before that
    private var trail: [(time: Double, place: SIMD2<Float>)] = []
    /// The side that it said last, and how it went there
    private var last: (side: SIMD2<Float>, way: SIMD2<Float>)?
    /// How far it has gone back since then
    private var back: Float = 0
    /// It has gone back, and the next swipe begins. That one can say the same again.
    private var isBack = false
    private var isPressing = false
    /// The sides of the ring that are down, and when they made a turn
    private var sides = SIMD2<Float>.zero, turned: Double?
    /// One of them was down since the pad went down.
    private var hadSide = false

    public init() {}

    /// With the `heading` of the snake, which can only turn to its sides, a slanting way means the turn.
    public mutating func move(to place: SIMD2<Float>, at time: Double, heading: Direction? = nil) -> Direction? {
        guard place != .zero else {
            trail = []
            last = nil
            (back, isBack) = (0, false)
            return nil
        }
        if let before = trail.last?.place {
            // one of the two numbers can come a little later than the other: then it is 0, and no thumb jumps like that
            if Self.jumps(from: before, to: place) { return nil }
            if trail.count == 1, Self.jumps(from: place, to: before) || isPressing { trail = [] }
            follow(place - before)
        }
        trail.append((time, place))
        while trail.count > 1, trail[1].time <= time - Thumb.quick { trail.removeFirst() }

        let way = place - trail[0].place, far = simd_abs(way), isNew = last == nil || isBack
        guard max(far.x, far.y) >= (isNew ? Thumb.reach : Thumb.again) else { return nil }
        let toSide: Direction = way.x > 0 ? .right : .left, upOrDown: Direction = way.y > 0 ? .up : .down
        var direction = max(far.x, far.y) > 1.25 * min(far.x, far.y) ? (far.x > far.y ? toSide : upOrDown) : nil
        let unit = simd_normalize(way)
        if let last {
            // a snake never turns around, and a hook at the end of a swipe is no turn
            if simd_dot(unit, last.side) < -Thumb.opposite || simd_dot(unit, last.way) > 0.5 && !isBack { return nil }
        }
        if isNew, let heading {
            if heading.isUpright, far.x >= 0.6 * far.y { direction = toSide }
            if !heading.isUpright, far.y >= 0.6 * far.x { direction = upOrDown }
        }
        guard let direction else { return nil }
        trail = [(time, place)]
        last = (direction.side, unit)
        (back, isBack) = (0, false)
        return direction
    }

    /// After a word, what goes on in the same way or back is not yet the next one: that begins where the thumb takes another way.
    private mutating func follow(_ step: SIMD2<Float>) {
        guard let last, step != .zero else { return }
        back = max(0, back - simd_dot(step, last.side))
        if back > 0.15 { isBack = true }
        let unit = simd_normalize(step)
        if simd_dot(unit, last.side) < -Thumb.opposite || simd_dot(unit, last.way) > 0.77 && !isBack { trail = [] }
    }

    /// The pad goes down, or up again. The thumb gets broader then, which is no way. True when it was pressed in the middle, and not
    /// at a side of the ring.
    @discardableResult public mutating func press(_ isDown: Bool) -> Bool {
        let wasPressing = isPressing
        isPressing = isDown
        trail = Array(trail.suffix(1))
        if isDown { hadSide = sides != .zero }
        return wasPressing && !isDown && !hadSide
    }

    /// The ring around the pad is pressed at a side, or between two of them, or no longer. A thumb in a hurry goes on to the next
    /// side without letting go, and that is one more turn. But when two sides go down nearly together, only one of them is meant.
    public mutating func ring(_ x: Float, _ y: Float, at time: Double, heading: Direction? = nil) -> Direction? {
        let before = sides
        sides = SIMD2(x, y)
        guard sides != .zero else {
            turned = nil
            return nil
        }
        hadSide = true
        let isNewX = x != 0 && x != before.x, isNewY = y != 0 && y != before.y
        guard isNewX || isNewY else { return nil }
        if let turned, time - turned < Thumb.slip { return nil }
        let toSide: Direction = x > 0 ? .right : .left, upOrDown: Direction = y > 0 ? .up : .down
        let direction: Direction
        if isNewX, isNewY {
            guard let heading else { return nil }
            direction = heading.isUpright ? toSide : upOrDown
        } else {
            direction = isNewX ? toSide : upOrDown
        }
        if heading.map({ $0.isUpright != direction.isUpright }) ?? true { turned = time }
        last = (direction.side, direction.side)
        (back, isBack) = (0, false)
        return direction
    }

    private static func jumps(from a: SIMD2<Float>, to b: SIMD2<Float>) -> Bool {
        b.x == 0 && abs(a.x) > 0.1 || b.y == 0 && abs(a.y) > 0.1
    }
}

private extension Direction {
    var isUpright: Bool { self == .up || self == .down }

    /// Where it is on the pad
    var side: SIMD2<Float> {
        switch self {
        case .up: SIMD2(0, 1)
        case .down: SIMD2(0, -1)
        case .left: SIMD2(-1, 0)
        case .right: SIMD2(1, 0)
        }
    }
}
