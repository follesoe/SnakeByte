/// The thumb on the cross of a game controller, or on its four round buttons.
///
/// It has to do alone what three fingers do on the arrow keys. In a tight turn it does not let go of one side before it is on the
/// next one, and that has to count at once. But a thumb that comes down between two sides only means one of them.
public struct Cross: Sendable {
    /// Two sides within so many seconds were one press, unless the thumb goes on to the second one.
    static let slip = 0.05

    private var sides = SIMD2<Float>.zero
    /// When it last made a turn
    private var turned = -Double.infinity
    /// This side came too soon after the one before. It counts when that one is let go first.
    private var early: Direction?

    public init() {}

    public var isDown: Bool { sides != .zero }

    /// What is down now: x to the right and y up, from -1 to 1. With the `heading` of the snake, which can only turn to its sides, two
    /// sides that come together mean the turn.
    public mutating func press(_ x: Float, _ y: Float, at time: Double, heading: Direction? = nil) -> Direction? {
        let before = sides
        sides = SIMD2(abs(x) < 0.5 ? 0 : x > 0 ? 1 : -1, abs(y) < 0.5 ? 0 : y > 0 ? 1 : -1)
        let toSide: Direction? = sides.x == 0 ? nil : sides.x > 0 ? .right : .left
        let upOrDown: Direction? = sides.y == 0 ? nil : sides.y > 0 ? .up : .down
        let isNewX = toSide != nil && sides.x != before.x, isNewY = upOrDown != nil && sides.y != before.y
        guard isNewX || isNewY else {
            defer { if toSide == nil || upOrDown == nil { early = nil } }
            guard let early, [toSide, upOrDown].compactMap(\.self) == [early] else { return nil }
            turned = time
            return early
        }
        early = nil
        let direction: Direction?
        if isNewX, isNewY {
            direction = heading.flatMap { $0 == .up || $0 == .down ? toSide : upOrDown }
        } else {
            direction = isNewX ? toSide : upOrDown
            if toSide != nil, upOrDown != nil, time - turned < Cross.slip {
                early = direction
                return nil
            }
        }
        if let direction, heading.map({ Key(direction).steers($0) != $0 }) ?? true { turned = time }
        return direction
    }
}
