import CoreGraphics
import Metal
import RealityKit
import SnakeByteArt
import SnakeByteKit
import simd

#if os(macOS)
import AppKit
typealias Colour = NSColor
#else
import UIKit
typealias Colour = UIColor
#endif

extension Colour {
    /// The numbers of the light itself, and not of how bright it looks
    convenience init(light: Vector, alpha: Float = 1) {
        let numbers = [CGFloat(light.x), CGFloat(light.y), CGFloat(light.z), CGFloat(alpha)]
        #if os(macOS)
        self.init(cgColor: CGColor(colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, components: numbers)!)!
        #else
        self.init(cgColor: CGColor(colorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, components: numbers)!)
        #endif
    }

    nonisolated convenience init(_ hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: alpha)
    }
}

/// Everything is measured in cells. On a screen a cell is as large as a unit of the scene, and on Vision Pro the maze is a
/// model on the table.
enum Model {
    #if os(visionOS)
    static let isOnTable = true
    static let cell: Float = 1 / 35
    #else
    static let isOnTable = false
    static let cell: Float = 1
    #endif

    /// The strength of a lamp that shines so many cells far
    static func light(_ intensity: Float) -> Float { intensity * cell * cell }
}

extension PointLightComponent {
    init(_ colour: Colour, _ intensity: Float, reach: Float) {
        self.init(color: colour, intensity: Model.light(intensity), attenuationRadius: reach * Model.cell)
    }
}

extension DirectionalLightComponent.Shadow {
    /// All of the maze in one picture, whose edges are this many cells apart
    static func over(_ cells: Float) -> Self {
        .init(shadowProjection: .fixed(zNear: Model.cell, zFar: 110 * Model.cell, orthographicScale: cells * Model.cell), depthBias: 1)
    }
}

extension LowLevelMesh {
    /// Room for this many corners and triangles
    static func empty(vertices: Int, indices: Int) throws -> LowLevelMesh {
        typealias Vertex = Shape.Vertex
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexCapacity = vertices
        descriptor.indexCapacity = indices
        descriptor.indexType = .uint32
        descriptor.vertexAttributes = [
            .init(semantic: .position, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.position)!),
            .init(semantic: .normal, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.normal)!),
            .init(semantic: .tangent, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.tangent)!),
            .init(semantic: .bitangent, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.bitangent)!),
            .init(semantic: .uv0, format: .float2, offset: MemoryLayout<Vertex>.offset(of: \.uv)!),
        ]
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: MemoryLayout<Vertex>.stride)]
        return try LowLevelMesh(descriptor: descriptor)
    }
}

extension MeshResource {
    static func make(_ shape: Shape) -> MeshResource {
        // it can only fail when there is no graphics chip
        let mesh = try! LowLevelMesh.empty(vertices: max(3, shape.vertices.count), indices: max(3, shape.indices.count))
        mesh.withUnsafeMutableBytes(bufferIndex: 0) { bytes in shape.vertices.withUnsafeBytes { bytes.copyMemory(from: $0) } }
        mesh.withUnsafeMutableIndices { bytes in shape.indices.withUnsafeBytes { bytes.copyMemory(from: $0) } }
        var low = Vector(repeating: .infinity), high = -low
        for vertex in shape.vertices {
            low = simd_min(low, vertex.position)
            high = simd_max(high, vertex.position)
        }
        if shape.isEmpty {
            low = .zero
            high = .zero
        }
        mesh.parts.replaceAll([.init(indexCount: shape.indices.count, bounds: BoundingBox(min: low, max: high))])
        return try! MeshResource(from: mesh)
    }
}

extension MeshResource {
    /// The sky from inside, with the picture twice around it
    static func dome(radius: Float) -> MeshResource {
        .make(Shape.net(48, 12) { around, up in
            let turn = around * 2 * Float.pi, high = mix(-0.15, 0.5, up) * .pi
            let out = Vector(sin(turn) * cos(high), sin(high), -cos(turn) * cos(high))
            return Shape.Vertex(out * radius, normal: -out, tangent: Vector(cos(turn), 0, sin(turn)), uv: SIMD2(around * 3, min(0.99, max(0.01, (up - 0.1) * 1.1))))
        })
    }

    /// A flat sheet
    static func sheet(size: Float) -> MeshResource {
        var shape = Shape()
        let up = Vector(0, 1, 0), east = Vector(1, 0, 0), half = size / 2
        func corner(_ x: Float, _ z: Float) -> Shape.Vertex {
            Shape.Vertex(Vector(x * half, 0, z * half), normal: up, tangent: east, uv: SIMD2(x + 1, 1 - z) / 2)
        }
        shape.quad(corner(-1, 1), corner(1, 1), corner(1, -1), corner(-1, -1))
        return .make(shape)
    }
}

extension TextureResource {
    static func make(_ picture: SnakeByteArt.Picture) async -> TextureResource {
        let image = await Task.detached { picture.image() }.value
        return try! await TextureResource(image: image, options: .init(semantic: .color, mipmapsMode: .allocateAndGenerateAll))
    }
}

extension MaterialParameters.Texture {
    /// It begins again where it ends.
    static func tiled(_ resource: TextureResource) -> Self {
        let sampler = MTLSamplerDescriptor()
        sampler.sAddressMode = .repeat
        sampler.tAddressMode = .repeat
        sampler.minFilter = .linear
        sampler.magFilter = .linear
        sampler.mipFilter = .linear
        sampler.maxAnisotropy = 8
        return .init(resource, sampler: .init(sampler))
    }
}

extension PhysicallyBasedMaterial {
    static func plain(_ colour: Colour, roughness: Float = 0.6, light: Colour? = nil, brightness: Float = 1) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = .init(tint: colour)
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = 0.0
        if let light {
            material.emissiveColor = .init(color: light)
            material.emissiveIntensity = brightness
        }
        return material
    }
}

/// Materials that shine by themselves
enum Glow {
    static func plain(_ texture: TextureResource) -> UnlitMaterial {
        var material = UnlitMaterial()
        material.color = .init(tint: .white, texture: .tiled(texture))
        return material
    }

    /// Lies over what is behind it.
    static func cover(_ colour: Colour, _ texture: TextureResource) -> UnlitMaterial {
        var material = UnlitMaterial()
        material.color = .init(tint: colour, texture: .init(texture))
        material.blending = .transparent(opacity: 1.0)
        material.writesDepth = false
        return material
    }
}

extension Entity {
    convenience init(_ mesh: MeshResource, _ material: any Material, castsShadow: Bool = true) {
        self.init()
        components.set(ModelComponent(mesh: mesh, materials: [material]))
        if !castsShadow { components.set(DynamicLightShadowComponent(castsShadow: false)) }
    }

    func paint(_ material: any Material) { components[ModelComponent.self]?.materials = [material] }
}

/// Many of the same thing in one go
@MainActor final class Crowd {
    let entity = Entity()
    private let data: LowLevelInstanceData
    private let capacity: Int

    init(_ mesh: MeshResource, _ material: any Material, capacity: Int, reach: Float = 60, castsShadow: Bool = true) {
        self.capacity = capacity
        data = try! LowLevelInstanceData(instanceCount: 0, instanceCapacity: capacity)
        entity.components.set(ModelComponent(mesh: mesh, materials: [material]))
        let bounds = BoundingBox(min: Vector(repeating: -reach), max: Vector(repeating: reach))
        entity.components.set(try! MeshInstancesComponent(mesh: mesh, instances: data, bounds: bounds))
        if !castsShadow { entity.components.set(DynamicLightShadowComponent(castsShadow: false)) }
        entity.isEnabled = false
    }

    func show(_ places: [simd_float4x4]) {
        let count = min(places.count, capacity)
        entity.isEnabled = count > 0
        guard count > 0 else { return }
        data.instanceCount = count
        data.replaceMutableTransforms { transforms in
            for i in 0..<count { transforms[i] = places[i] }
        }
    }
}

extension simd_float4x4 {
    init(at place: Vector, scale: Vector = Vector(repeating: 1), right: Vector = Vector(1, 0, 0), up: Vector = Vector(0, 1, 0), back: Vector = Vector(0, 0, 1)) {
        self.init(SIMD4(right * scale.x, 0), SIMD4(up * scale.y, 0), SIMD4(back * scale.z, 0), SIMD4(place, 1))
    }
}
