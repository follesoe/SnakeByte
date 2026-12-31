import Foundation
import RealityKit
import SnakeByteArt
import SnakeByteKit
import simd

/// Bits that fly around: juice, leaves, stone and fireworks.
@MainActor final class Bits {
    /// Each kind has a colour of its own.
    enum Kind: Int, CaseIterable {
        case red, green, gold, white, blue

        /// The colours of the fireworks
        static let rockets = [red, green, gold, white]
    }

    private struct Bit {
        var at: Vector, speed: Vector
        var life: Float, size: Float
        var kind: Kind
        var turn = simd_quatf(angle: Float.random(in: 0..<6), axis: simd_normalize(Vector(Float.random(in: -1...1), 1, Float.random(in: -1...1))))
        /// It burns in the sky, and hardly falls.
        var isLight = false
    }

    let entity = Entity()
    private var bits: [Bit] = []
    private var crowds: [Crowd] = []

    /// A material for each kind, for what falls down and for what burns in the sky
    init(_ mesh: MeshResource, falling: [any Material], burning: [any Material]) {
        // with shadows, the whole maze gets dark now and then
        crowds = falling.map { Crowd(mesh, $0, capacity: 160, castsShadow: false) } + burning.map { Crowd(mesh, $0, capacity: 300, castsShadow: false) }
        for crowd in crowds { entity.addChild(crowd.entity) }
    }

    func throwing(_ kind: Kind, _ count: Int, from place: Vector, speed: Float, size: Float) {
        for _ in 0..<count where bits.count < 300 {
            let angle = Float.random(in: 0..<2 * .pi), fast = speed * Float.random(in: 0.4...1), up = speed * Float.random(in: 0.5...1.4)
            bits.append(Bit(at: place, speed: Vector(cos(angle) * fast, up, sin(angle) * fast), life: .random(in: 0.35...0.85), size: size, kind: kind))
        }
    }

    /// A rocket, far behind the walls
    func burst(_ kind: Kind) {
        let place = Vector(.random(in: -17...17), .random(in: 9...16), .random(in: -32 ... -24))
        for _ in 0..<60 where bits.count < 420 {
            let up = Float.random(in: -1...1), angle = Float.random(in: 0..<2 * .pi), across = (1 - up * up).squareRoot()
            let way = Vector(across * cos(angle), up, across * sin(angle)) * Float.random(in: 10...13)
            bits.append(Bit(at: place, speed: way, life: .random(in: 0.9...1.6), size: 0.20, kind: kind, isLight: true))
        }
    }

    func clear() { bits.removeAll() }

    /// After a climb everything is a floor lower.
    func move(by way: Vector) {
        for i in bits.indices { bits[i].at += way }
    }

    func draw(for time: Float) {
        for i in bits.indices {
            if bits[i].isLight {
                bits[i].speed *= exp(-1.7 * time)
                bits[i].speed.y -= 1.6 * time
            } else {
                bits[i].speed.y -= 11 * time
            }
            bits[i].at += bits[i].speed * time
            if !bits[i].isLight && bits[i].at.y < bits[i].size / 2 && bits[i].speed.y < 0 {
                bits[i].at.y = bits[i].size / 2
                bits[i].speed *= Vector(0.6, -0.4, 0.6)
            }
            bits[i].life -= time
        }
        bits.removeAll { $0.life <= 0 }
        for (i, crowd) in crowds.enumerated() {
            crowd.show(bits.filter { $0.kind.rawValue + ($0.isLight ? Kind.allCases.count : 0) == i }.map { bit in
                let size = bit.size * clamp(bit.life * 4)
                let turn = simd_float3x3(bit.turn * simd_quatf(angle: bit.life * 6, axis: Vector(1, 0, 0)))
                return simd_float4x4(at: bit.at, scale: Vector(repeating: size), right: turn.columns.0, up: turn.columns.1, back: turn.columns.2)
            })
        }
    }
}
