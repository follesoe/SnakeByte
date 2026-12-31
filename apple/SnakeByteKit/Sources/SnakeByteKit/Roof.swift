import Foundation
import simd

/// The end of the climb: the snake goes around in smaller and smaller circles, and then its head goes up.
public struct Roof: Way, Sendable {
    public static let arrival: Float = 10  // seconds until it lies there
    public static let length: Float = 61
    public static let middle = Vector(0.3, 0, 2)
    static let spacing: Float = 0.1

    /// The nose, and the time since the snake came through the gate.
    public private(set) var nose: Float = -1
    public private(set) var age: Float = 0
    /// 1 when it looks at the moon.
    public private(set) var raised: Float = 0
    public var end: Float { nose - Roof.length }

    private let way: [Vector]

    public init() {
        let widest: Float = 4.3, pitch: Float = 0.86, circles: Float = 3.25, start: Float = 10.5
        func at(_ t: Float) -> Vector {
            // first over to the right, and then around to the left
            if t < 1 {
                let z = mix(12, Roof.middle.z, t)
                return Vector(mix(0.5, Roof.middle.x + widest, smooth((start - z) / (start - Roof.middle.z))), 0, z)
            }
            let angle = (t - 1) * 2 * Float.pi, radius = widest - pitch * (t - 1)
            return Vector(Roof.middle.x + radius * cos(angle), 0, Roof.middle.z - radius * sin(angle))
        }
        var way = [at(0)], gone: Float = 0, last = at(0)
        let parts = 8000
        for i in 1...parts {
            let now = at((1 + circles) * Float(i) / Float(parts))
            gone += simd_distance(now, last)
            last = now
            if gone >= Roof.spacing * Float(way.count) { way.append(now) }
        }
        self.way = way
    }

    public mutating func frame(_ time: Float) {
        age += time
        let left = 1 - clamp(age / Roof.arrival), whole = Roof.spacing * Float(way.count - 1)
        nose = mix(whole, -1, left * left.squareRoot())
        raised = smooth((age - Roof.arrival + 0.8) / 1.8)
    }

    public func place(_ along: Float) -> Place {
        func at(_ along: Float) -> Vector {
            let part = along / Roof.spacing
            var place = Vector(0.5, 0, 12 - along)
            if part > 0 {
                let i = min(Int(part), way.count - 2)
                place = mix(way[i], way[i + 1], part - Float(i))
            }
            place.y = World.ground(atZ: place.z) + 2.25 * raised * smooth((4.3 - (nose - along)) / 3.1)
            return place
        }
        var place = Place(at: at(along), forward: simd_normalize(at(along + 0.1) - at(along - 0.1)))
        // up there it sways
        let up = max(0, place.at.y / 2.25)
        place.at += place.right * (0.16 * up * up * sin(age * 1.7))
        return place
    }
}
