import SnakeByteKit
import simd

/// Triangles, on their way to the graphics chip.
public struct Shape: Sendable {
    /// As it lies in the memory of the graphics chip
    public struct Vertex: Sendable {
        public var position: Vector
        public var normal: Vector
        /// The way that the picture on it goes to the right and up
        public var tangent: Vector, bitangent: Vector
        public var uv: SIMD2<Float>

        public init(_ position: Vector, normal: Vector, tangent: Vector, uv: SIMD2<Float>) {
            self.position = position
            self.normal = normal
            self.tangent = tangent
            bitangent = simd_cross(normal, tangent)
            self.uv = uv
        }
    }

    public var vertices: [Vertex] = []
    public var indices: [UInt32] = []

    public init() {}

    public var isEmpty: Bool { indices.isEmpty }

    /// Four corners anticlockwise
    public mutating func quad(_ a: Vertex, _ b: Vertex, _ c: Vertex, _ d: Vertex) {
        let first = UInt32(vertices.count)
        vertices += [a, b, c, d]
        indices += [first, first + 1, first + 2, first, first + 2, first + 3]
    }

    /// A flat face with four corners anticlockwise, and the same place in the picture for all of it.
    public mutating func quad(_ a: Vector, _ b: Vector, _ c: Vector, _ d: Vector, uv: SIMD2<Float> = .zero) {
        let normal = simd_normalize(simd_cross(b - a, d - a)), tangent = simd_normalize(b - a)
        quad(
            Vertex(a, normal: normal, tangent: tangent, uv: uv), Vertex(b, normal: normal, tangent: tangent, uv: uv),
            Vertex(c, normal: normal, tangent: tangent, uv: uv), Vertex(d, normal: normal, tangent: tangent, uv: uv))
    }

    /// A net with this many meshes, where the last ones lie on the first ones or not.
    public static func net(_ across: Int, _ along: Int, _ at: (Float, Float) -> Vertex) -> Shape {
        var shape = Shape()
        for j in 0...along {
            for i in 0...across { shape.vertices.append(at(Float(i) / Float(across), Float(j) / Float(along))) }
        }
        let row = UInt32(across + 1)
        for j in 0..<UInt32(along) {
            for i in 0..<UInt32(across) {
                let a = j * row + i
                shape.indices += [a, a + 1, a + row + 1, a, a + row + 1, a + row]
            }
        }
        return shape
    }

    public mutating func add(_ other: Shape, at place: Vector = .zero) {
        let first = UInt32(vertices.count)
        vertices += other.vertices.map { vertex in
            var vertex = vertex
            vertex.position += place
            return vertex
        }
        indices += other.indices.map { $0 + first }
    }
}
