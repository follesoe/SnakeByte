import Foundation
import RealityKit
import SnakeByteArt
import SnakeByteKit
import simd

/// The body of the snake in one piece, so that it has a real shadow. Every other block is darker.
@MainActor private final class BlockBody {
    static let most = 960

    let entity: Entity
    private let mesh: LowLevelMesh
    private let shapes: [Shape]

    init(_ coat: Coat, _ material: any Material) {
        shapes = [false, true].map { BlockThings.piece(isDark: $0, coat) }
        let corners = shapes[0].vertices.count, sides = shapes[0].indices.count
        mesh = try! LowLevelMesh.empty(vertices: BlockBody.most * corners, indices: BlockBody.most * sides)
        mesh.withUnsafeMutableIndices { [shapes] bytes in
            let indices = bytes.bindMemory(to: UInt32.self)
            for i in 0..<BlockBody.most {
                for (j, index) in shapes[i & 1].indices.enumerated() { indices[i * sides + j] = UInt32(i * corners) + index }
            }
        }
        entity = Entity(try! MeshResource(from: mesh), material)
    }

    /// The first of these is this number from the nose.
    func show(_ places: [simd_float4x4], from first: Int) {
        let count = min(places.count, BlockBody.most - first)
        entity.isEnabled = count > 0
        guard count > 0 else { return }
        var low = Vector(repeating: .infinity), high = -low
        mesh.replaceUnsafeMutableBytes(bufferIndex: 0) { bytes in
            let all = bytes.bindMemory(to: Shape.Vertex.self)
            for i in 0..<count {
                let shape = shapes[(first + i) & 1], place = places[i], corners = shape.vertices.count
                let x = Vector(place.columns.0.x, place.columns.0.y, place.columns.0.z), y = Vector(place.columns.1.x, place.columns.1.y, place.columns.1.z)
                let z = Vector(place.columns.2.x, place.columns.2.y, place.columns.2.z), at = Vector(place.columns.3.x, place.columns.3.y, place.columns.3.z)
                let turn = simd_float3x3(simd_normalize(x), simd_normalize(y), simd_normalize(z))
                low = simd_min(low, at - 1)
                high = simd_max(high, at + 1)
                shape.vertices.withUnsafeBufferPointer { vertices in
                    for j in 0..<corners {
                        var vertex = vertices[j]
                        let p = vertex.position
                        vertex.position = at + x * p.x + y * p.y + z * p.z
                        vertex.normal = turn * vertex.normal
                        vertex.tangent = turn * vertex.tangent
                        vertex.bitangent = turn * vertex.bitangent
                        all[(first + i) * corners + j] = vertex
                    }
                }
            }
        }
        let sides = shapes[0].indices.count
        mesh.parts.replaceAll([.init(indexOffset: first * sides * MemoryLayout<UInt32>.stride, indexCount: count * sides, bounds: BoundingBox(min: low, max: high))])
    }
}

/// A snake of blocks. It lies wherever its sight says, and shines a little.
@MainActor final class BlockSnake {
    /// How far apart its pieces are
    private static let piece: Float = 0.80

    let root = Entity()
    private let body: BlockBody
    private let head = Entity(), tongue = Entity(), lantern = Entity()
    private var eyes: [(open: Entity, shut: Entity)] = []

    init(_ coat: Coat, _ paint: PhysicallyBasedMaterial, _ lamp: PhysicallyBasedMaterial) {
        body = BlockBody(coat, paint)
        root.addChild(body.entity)
        // it shines a little, so that one finds it in the night
        var skin = paint
        skin.emissiveColor = lamp.emissiveColor
        skin.emissiveIntensity = coat.glow
        body.entity.paint(skin)
        head.addChild(Entity(.make(BlockThings.head(coat)), skin))
        for side: Float in [-1, 1] {
            let eye = (open: Entity(.make(BlockThings.eye(side)), paint), shut: Entity(.make(BlockThings.lid(coat)), skin))
            for entity in [eye.open, eye.shut] {
                entity.position = BlockThings.eyePlace(side)
                head.addChild(entity)
            }
            eyes.append(eye)
        }
        tongue.components.set(ModelComponent(mesh: .make(BlockThings.tongue), materials: [paint]))
        tongue.position = Vector(0, 0.17, -0.62)
        head.addChild(tongue)
        root.addChild(head)
        lantern.components.set(PointLightComponent(Colour(red: CGFloat(coat.light.x), green: CGFloat(coat.light.y), blue: CGFloat(coat.light.z), alpha: 1), 0, reach: 7))
        root.addChild(lantern)
    }

    /// How bright it makes it around itself, where it is dark
    func shine(_ intensity: Float) { lantern.components[PointLightComponent.self]?.intensity = intensity }

    func draw(_ sight: Sight) {
        let head = Head(sight)
        self.head.isEnabled = sight.isHeadVisible
        let near = smooth((sight.last - sight.nose) / 0.7 + 1)
        // flat after a blow
        let squash = sight.crash * 0.45, bite = sight.flash * 0.16
        self.head.setTransformMatrix(
            simd_float4x4(
                at: head.middle + head.up * (0.02 + hop(sight, 0) * 0.5), scale: Vector(1 + squash * 0.5 + bite, 1 - squash + bite, 1 - squash * 0.4 + bite) * max(0.02, near),
                right: head.right, up: head.up, back: -head.forward), relativeTo: root)
        let blink = sight.seconds.truncatingRemainder(dividingBy: 3.7) < 0.13 || sight.crash > 0.05
        for eye in eyes {
            (eye.open.isEnabled, eye.shut.isEnabled) = (!blink, blink)
            eye.open.scale = Vector(repeating: 1 + 0.25 * sight.flash)
        }
        let flick = sight.seconds.truncatingRemainder(dividingBy: 1.9)
        let out = flick < 0.40 ? sin(flick / 0.40 * .pi) : 0
        tongue.isEnabled = out > 0.02
        tongue.scale = Vector(1, 1, max(0.02, out) * 0.8)
        lantern.position = head.middle + head.forward * 0.4 + Vector(0, 1.3, 0)
        // after a crash its light goes with it
        lantern.isEnabled = sight.first < sight.nose - 0.35

        var places: [simd_float4x4] = [], number = 0
        let first = max(sight.end, sight.first), last = min(sight.nose, sight.last)
        var i = 0
        while true {
            let toNose = 1.36 + Float(i) * BlockSnake.piece, along = sight.nose - toNose
            guard along > first else { break }
            if along < last + 0.3 {
                // smaller towards the tail, and where it comes from the stairs or goes up to them
                let toTail = along - sight.end
                var size = mix(0.42, 1, smooth(toTail / 3.4)) * smooth((along - first) / 0.6) * smooth((last - along + 0.3) / 0.6)
                for meal in sight.meals { size += 0.30 * exp(-(toNose - meal) * (toNose - meal) * 2.2) }
                let place = sight.way.place(along), up = simd_cross(place.right, place.forward)
                if places.isEmpty { number = i }
                places.append(
                    simd_float4x4(
                        at: place.at + up * (0.01 + hop(sight, toNose) * size), scale: Vector(size, size, min(1.05, size)), right: place.right, up: up, back: -place.forward))
            }
            i += 1
        }
        body.show(places, from: number)
    }

    /// The snake goes in small jumps, one piece after the other.
    private func hop(_ sight: Sight, _ toNose: Float) -> Float {
        pow(max(0, sin((sight.nose - toNose) * 1.05 + sight.nose * 0.55)), 2) * 0.13
    }

    #if DEBUG
    /// For the icons: its head can be larger, and it looks to the front.
    func pose(head larger: Float, _ paint: PhysicallyBasedMaterial) {
        head.scale *= larger
        for (eye, side) in zip(eyes, [-1, 1] as [Float]) {
            eye.open.components.set(ModelComponent(mesh: .make(BlockThings.eye(side, fromFront: true)), materials: [paint]))
            // a little higher, so that its pupils are not cut off by the head
            eye.open.position = BlockThings.eyePlace(side) + Vector(0, 0.09, 0)
        }
    }
    #endif
}
