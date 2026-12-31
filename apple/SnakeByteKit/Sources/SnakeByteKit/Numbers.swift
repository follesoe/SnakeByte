import simd

public typealias Vector = SIMD3<Float>

public func clamp(_ x: Float, _ low: Float = 0, _ high: Float = 1) -> Float { min(high, max(low, x)) }

public func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }
public func mix(_ a: Vector, _ b: Vector, _ t: Float) -> Vector { a + (b - a) * t }

/// From 0 to 1 while x goes from `from` to `to`, without a corner at either end.
public func smooth(_ x: Float, from: Float = 0, to: Float = 1) -> Float {
    let t = clamp((x - from) / (to - from))
    return t * t * (3 - 2 * t)
}

/// Follows something without a jump in its speed.
public struct Follower<Value: SIMD>: Sendable where Value.Scalar == Float, Value: Sendable {
    public var value: Value
    private var speed: Value

    public init(_ value: Value) {
        self.value = value
        speed = .zero
    }

    /// Goes towards the target, which it reaches in about this time.
    public mutating func follow(_ target: Value, within time: Float, for seconds: Float) {
        let omega = 2 / time, x = omega * seconds
        let fall = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let away = value - target
        let push = (speed + away * omega) * seconds
        speed = (speed - push * omega) * fall
        value = target + (away + push) * fall
    }

    public mutating func stop(at value: Value) {
        self.value = value
        speed = .zero
    }

    /// Somewhere else, and still as fast.
    public mutating func move(by way: Value) {
        value += way
    }
}
