import Foundation
import simd

/// Where the camera is, and what it looks at.
public struct Shot: Sendable {
    public var eye: Vector
    public var target: Vector
    /// How much one sees from the top to the bottom, in radians
    public var opening: Float

    public init(eye: Vector, target: Vector, opening: Float) {
        self.eye = eye
        self.target = target
        self.opening = opening
    }

    /// Where in the picture a point is, from 0 to 1 from the left and from the top
    public func place(of point: Vector, aspect: Float) -> SIMD2<Float> {
        let ahead = simd_normalize(target - eye), right = simd_normalize(simd_cross(ahead, Vector(0, 1, 0))), up = simd_cross(right, ahead)
        let way = point - eye, far = simd_dot(way, ahead) * tan(opening / 2)
        guard far > 0 else { return SIMD2(-1, 2) }
        return SIMD2(0.5 + simd_dot(way, right) / far / aspect / 2, 0.5 - simd_dot(way, up) / far / 2)
    }

    public static func mix(_ a: Shot, _ b: Shot, _ t: Float) -> Shot {
        Shot(eye: SnakeByteKit.mix(a.eye, b.eye, t), target: SnakeByteKit.mix(a.target, b.target, t), opening: SnakeByteKit.mix(a.opening, b.opening, t))
    }
}

/// The parts of the picture where the maze cannot be, as parts of its height and width
public struct Cover: Equatable, Sendable {
    public var top: Float, bottom: Float, left: Float, right: Float
    /// A sign in each of the two corners at the top: how far it reaches from the side, and from the top
    public var signs: SIMD2<Float>

    public init(top: Float = 0, bottom: Float = 0, left: Float = 0, right: Float = 0, signs: SIMD2<Float> = .zero) {
        self.top = top
        self.bottom = bottom
        self.left = left
        self.right = right
        self.signs = signs
    }

    /// As much on both sides
    public init(top: Float, bottom: Float, sides: Float) { self.init(top: top, bottom: bottom, left: sides, right: sides) }
}

/// The camera, and how it follows the snake.
public struct Camera: Sendable {
    public enum Mode: String, CaseIterable, Codable, Sendable {
        case tower, close, behind
    }

    public private(set) var mode: Mode
    /// The width of the picture divided by its height
    public var aspect: Float = 16 / 9
    public var covered = Cover()

    private var before: Mode
    private var change: Float = 1  // from the one before to this one
    private var arrived: Float = 0
    private var tower = Follower(Vector.zero), close = Follower(Vector(0, 0, 6.6)), behind = Follower(Vector(0.5, 0.5, 10))
    private var yaw = Follower(SIMD2<Float>.zero), look = Follower(SIMD2<Float>.zero)

    /// 1 when there is something to see above the way out: the picture from the tower then goes a little higher.
    public var gate: Float = 0
    /// How steep the camera looks down from the tower where there is height to spare, and how much it sees from the top to the bottom.
    /// The maze is as wide as the picture then, so it can lie down and show its depth, with the world above and below it.
    private static let tilted: (steep: Float, opening: Float) = (1.02, 1.0)
    /// Whether the picture from the tower goes a little to where the snake is
    public var leans = true

    public init(mode: Mode = .tower) {
        self.mode = mode
        before = mode
    }

    /// 1 where a maze as wide as the picture leaves much of the height free, as on a phone that is held upright, and 0 where it needs it all
    public var spare: Float {
        smooth(aspect * (1 - covered.left - covered.right) / max(0.1, 1 - covered.top - covered.bottom), from: 1.02, to: 0.84)
    }

    /// 1 while all of the maze is in the picture
    public var whole: Float { mode == .tower ? change : before == .tower ? 1 - change : 0 }

    public mutating func use(_ mode: Mode) {
        guard mode != self.mode else { return }
        before = self.mode
        self.mode = mode
        change = 0
    }

    /// A new maze. After a climb everything is a floor lower now, and the camera goes up from there.
    /// How far the tower still is from this maze, after a climb
    public var climbed: Vector { tower.value }

    public mutating func enter(climbing: Bool) {
        arrived = 0
        if climbing {
            let lower = Vector(0, -World.rise, World.next)
            tower.stop(at: tower.value + lower)
            close.stop(at: close.value + lower)
            behind.stop(at: behind.value + lower)
        } else {
            tower.stop(at: .zero)
            close.stop(at: Vector(0, 0, 6.6))
            behind.stop(at: Vector(0.5, 0.5, 10))
            yaw.stop(at: .zero)
        }
    }

    /// `looking` is where the player wants to look: to the right and up, from -1 to 1.
    public mutating func follow(_ nose: Place, looking: SIMD2<Float>, isWaiting: Bool, isLeaving: Bool, for time: Float) {
        guard time > 0 else { return }
        arrived += time
        // up to the next maze it has to be there before the snake sets off
        let hurried = isWaiting ? 0 : smooth(arrived - 0.55)
        // the whole maze stays in the picture, and leans a little towards the snake
        tower.follow(leans ? Vector(nose.at.x * 0.045, 0, nose.at.z * 0.045) : .zero, within: SnakeByteKit.mix(0.22, 0.9, hurried), for: time)
        // a look ahead, but never far outside the walls
        var ahead = nose.at + nose.forward * 2.6
        let edge: Float = aspect > 1.5 ? 6 : aspect > 1 ? 7.5 : 11
        ahead.x = clamp(ahead.x, -edge, edge)
        ahead.z = isLeaving ? -9.5 : clamp(ahead.z, -7.2, 6.6)
        ahead.y = 0
        close.follow(ahead, within: SnakeByteKit.mix(0.34, 0.62, hurried), for: time)
        behind.follow(nose.at + Vector(nose.forward.x, 0, nose.forward.z) * 1.7 + Vector(0, 0.5, 0), within: 0.16, for: time)
        let heading = atan2(-nose.forward.x, -nose.forward.z)
        yaw.follow(SIMD2(yaw.value.x + (heading - yaw.value.x).remainder(dividingBy: 2 * .pi), 0), within: 0.34, for: time)
        look.follow(looking, within: 0.22, for: time)
        change = min(1, change + time / 0.7)
    }

    public var shot: Shot {
        let now = shot(mode)
        return change < 1 ? Shot.mix(shot(before), now, smooth(change)) : now
    }

    /// Looks at a point from so far away, so steep and so far around it.
    private func looking(at: Vector, far: Float, steep: Float, around: Float, opening: Float) -> Shot {
        let around = around - look.value.x * 0.7, steep = clamp(steep - look.value.y * 0.45, 0.18, 1.45)
        let to = Vector(sin(around) * cos(steep), sin(steep), cos(around) * cos(steep))
        return Shot(eye: at + to * far, target: at, opening: opening)
    }

    private func shot(_ mode: Mode) -> Shot {
        switch mode {
        case .tower: return towerShot
        case .close: return looking(at: close.value, far: aspect > 1.5 ? 19.5 : aspect > 1 ? 22 : 27, steep: 0.90, around: 0, opening: 0.66)
        case .behind: return looking(at: behind.value, far: aspect > 1 ? 6.6 : 8.4, steep: 0.62, around: yaw.value.x, opening: 1.02)
        }
    }

    /// From the tower one sees the whole maze, whatever the shape of the picture, and nothing of it is under a sign.
    private var towerShot: Shot {
        // from further above when the picture is high, but not when it is much higher than the maze
        let steep = SnakeByteKit.mix(SnakeByteKit.mix(1.02, 1.25, smooth(aspect, from: 1.5, to: 0.7)), Camera.tilted.steep, spare)
        let opening = SnakeByteKit.mix(0.55, Camera.tilted.opening, spare)
        let edge = Vector(0, 1.7, -12.1) + Vector(0, 0.9, -0.5) * smooth(gate)
        let corners = [Vector(-15.2, 0.7, 12.1), Vector(15.2, 0.7, 12.1), edge + Vector(-15.2, 0, 0), edge + Vector(15.2, 0, 0)]
        let half = tan(opening / 2), back = Vector(0, sin(steep), cos(steep)), up = Vector(0, cos(steep), -sin(steep))
        let top = 1 - 2 * covered.top, bottom = 1 - 2 * covered.bottom
        // the nearest place for the camera that has them all in the picture
        var far: Float = 10, middle: Float = 0, aside: Float = 0
        let free = 2 - 2 * (covered.left + covered.right)
        for _ in 0..<24 {
            var high = -Float.infinity, low = Float.infinity, east = -Float.infinity, west = Float.infinity, wall: [SIMD2<Float>] = []
            for corner in corners {
                let depth = far - simd_dot(corner, back), y = simd_dot(corner, up) - middle
                high = max(high, y / depth / half)
                low = min(low, y / depth / half)
                east = max(east, (corner.x - aside) / depth / (half * aspect))
                west = min(west, (corner.x - aside) / depth / (half * aspect))
                if corner.x > 0 { wall.append(SIMD2(corner.x / depth / (half * aspect), y / depth / half)) }
            }
            var size = max((east - west) / free, (high - low) / (top + bottom))
            // the walls come nearer to the sides further down, up to where the signs in the corners end
            let front = wall[0], rear = wall[1], end = 1 - 2 * covered.signs.y
            if end < rear.y {
                let beside = rear + (front - rear) * min(1, (rear.y - end) / (rear.y - front.y))
                size = max(size, beside.x / (1 - 2 * covered.signs.x))
            }
            // in the middle of the free part
            middle += ((high + low) - (top - bottom)) / 2 * half * far
            aside += ((east + west) / 2 - (covered.left - covered.right)) * half * aspect * far
            far *= SnakeByteKit.mix(1, size, 0.8)
        }
        let at = tower.value + up * middle + Vector(aside, 0, 0)
        return looking(at: at, far: far, steep: steep, around: 0, opening: opening)
    }

    /// The title: over the wall to the castle and the moon, a little to the left and to the right
    /// In a high picture there is a menu that begins so far down.
    public static func title(seconds: Float, aspect: Float, menu: Float = 0.71) -> Shot { title(swing: sin(seconds * 0.13), aspect: aspect, menu: menu) }

    private static func title(swing: Float, aspect: Float, menu: Float) -> Shot {
        let high = smooth(aspect, from: 1.4, to: 0.6)
        // In a high picture there is less to see to the sides, so it looks to the castle. It sees more of the ground too: the castle is
        // below the name then, and between the mountain and the menu there is a meadow for the snake.
        let eye = Vector(swing * SnakeByteKit.mix(7, 3, high) - 1, SnakeByteKit.mix(4.6, 6, high), SnakeByteKit.mix(18.5, 18, high))
        // on a small phone the menu begins further up, and so does everything else
        let up = min(max((menu - 0.71) * 47, -6), 1)
        return Shot(eye: eye, target: eye + Vector(swing * 0.8 + 4.6 * high, SnakeByteKit.mix(-0.6, up, high), -28), opening: SnakeByteKit.mix(0.80, 1.4, high))
    }

    /// The part of the first maze that is seen on the title, wherever the camera is, above a menu that begins so far down in the picture.
    /// All of it if that is too little for a snake.
    public static func meadow(aspect: Float, above menu: Float) -> Meadow {
        let shots = [-0.6, 0, 0.6].map { title(swing: $0, aspect: aspect, menu: menu) }
        func isSeen(_ cell: Cell) -> Bool {
            shots.allSatisfy { shot in
                let at = shot.place(of: World.middle(cell), aspect: aspect)
                return 0.08...0.92 ~= at.x && at.y < menu - 0.012
            }
        }
        // nearer to the camera one sees fewer columns, so it is either wide or deep
        let all = Meadow.all, meadows = all.rows.dropFirst(3).compactMap { row -> Meadow? in
            let columns = all.columns.filter { isSeen(Cell($0, row)) }
            return columns.count < 7 ? nil : Meadow(columns: columns.first!...columns.last!, rows: all.rows.lowerBound...row)
        }
        return meadows.max { min($0.columns.count, $0.rows.count * 3 / 2) < min($1.columns.count, $1.rows.count * 3 / 2) } ?? .all
    }

    /// Around the roof and down to the snake, which looks at the moon at the end
    public static func roof(age: Float, from first: Shot, aspect: Float) -> Shot {
        let t = smooth(age / 11.5), drift = max(0, age - 11.5), narrow = max(1, 1.45 / aspect)
        let around = SnakeByteKit.mix(0.75, -0.33, t) + 0.07 * sin(drift * 0.16), far = SnakeByteKit.mix(19, 9.6, t) * narrow
        let middle = Roof.middle + Vector(0, 0, SnakeByteKit.mix(0, -1.5, t))
        let shot = Shot(
            eye: middle + Vector(sin(around) * far, SnakeByteKit.mix(12.5, 1.3, t), cos(around) * far),
            target: middle + Vector(SnakeByteKit.mix(0, -0.9 / narrow, t), SnakeByteKit.mix(0, 2.75, t), 0), opening: SnakeByteKit.mix(0.62, 0.80, t))
        return Shot.mix(first, shot, smooth(age / 1.8))
    }
}
