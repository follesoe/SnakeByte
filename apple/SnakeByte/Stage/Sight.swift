import RealityKit
import SnakeByteArt
import SnakeByteKit

/// What there is to see right now
struct Sight {
    enum Place { case maze, title, roof }

    struct Bait {
        var id: Int
        var at: Vector
        var age: Float
    }

    var place = Place.maze
    var maze = 1
    var seconds: Float = 0
    var way: any Way = Trail()
    var nose: Float = 0, end: Float = 0
    /// The part of the way that one can see. The rest is behind the light on the stairs.
    var first = -Float.infinity, last = Float.infinity
    var baits: [Bait] = []
    var meals: [Float] = []
    /// 1 when something has just happened, and then less and less
    var flash: Float = 0, crash: Float = 0
    /// How far up the bars at the entrance and the exit are
    var entrance: Float = 0, exit: Float = 1
    /// How bright it shines from the stairs
    var lightBelow: Float = 1, lightAbove: Float = 0

    var isHeadVisible: Bool { nose - 0.5 <= last && nose - 0.35 >= first }

    /// What there is to see of a climb now. The gate can be open for a picture of it.
    mutating func follow(_ climb: Climb, exitIsOpen: Bool, for time: Float) {
        let trail = climb.trail
        flash.go(to: 0, by: 3.2 * time)
        crash.go(to: 0, by: 1.1 * time)
        if exitIsOpen { exit.go(to: 0, by: 1.8 * time) }
        lightAbove.go(to: exitIsOpen ? 1 : 0, by: 2.5 * time)
        // the bars come up behind its tail
        if climb.entranceIsShut && trail.end >= 0.9 { entrance.go(to: 1, by: 4 * time) }
        lightBelow.go(to: trail.end > -1 ? 0 : 1, by: 2 * time)
        maze = climb.game.maze
        seconds = climb.seconds
        way = trail
        nose = trail.nose
        end = trail.end
        meals = climb.meals
        first = -1
        last = .infinity
        if let gate = climb.gate { last = Float(gate) + 3 }
        baits = climb.apples.map { Bait(id: $0.id, at: World.middle($0.cell), age: climb.seconds - $0.born) }
    }
}

extension Float {
    /// So far, and never past it
    mutating func go(to target: Float, by step: Float) {
        self = self < target ? min(target, self + step) : max(target, self - step)
    }
}

/// The snake's head, from its middle to its nose
struct Head {
    var middle: Vector, forward: Vector, right: Vector, up: Vector

    init(_ sight: Sight) {
        let front = sight.way.place(sight.nose).at, behind = sight.way.place(sight.nose - 0.95).at
        forward = simd_normalize(front - behind)
        right = simd_normalize(Vector(-forward.z, 0, forward.x))
        up = simd_cross(right, forward)
        middle = front - forward * (0.58 + 0.12 * sight.crash)
    }
}

extension BloomOptionsComponent {
    init(strength: Float, threshold: Float, blurRadius: Float) {
        self.init()
        self.strength = strength
        self.threshold = threshold
        self.blurRadius = blurRadius
    }
}
