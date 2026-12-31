import RealityKit
import SnakeByteKit

/// The name of the game as it hangs in front of the camera: the letters, and the dark edge around them.
///
/// The letters are thick, and what is behind them moves to the middle of the picture. So one edge would be missing at the top
/// and on the left. The edge is a drawing of its own, further away and larger by as much, and is seen around the front of the
/// letters wherever they are.
@MainActor struct Title {
    let letters = Entity(), edge = Entity()
    private static let behind: Float = 1.14

    var isEnabled: Bool {
        get { letters.isEnabled }
        nonmutating set { for entity in [letters, edge] { entity.isEnabled = newValue } }
    }

    func hang(on camera: Entity) { for entity in [letters, edge] { camera.addChild(entity) } }

    func takeDown() { for entity in [letters, edge] { entity.removeFromParent() } }

    func place(at position: Vector, scale: Float, orientation: simd_quatf) {
        for (entity, far) in [(letters, 1), (edge, Self.behind)] {
            entity.position = position * far
            entity.scale = Vector(repeating: scale * far)
            entity.orientation = orientation
        }
    }
}
