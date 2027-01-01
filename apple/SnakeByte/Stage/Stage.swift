import CoreGraphics
import Foundation
import RealityKit
import SnakeByteArt
import SnakeByteKit
import simd

/// Everything in three dimensions: the camera, the world of blocks, and what flies around.
@MainActor final class Stage {
    let root = Entity()
    /// The maze and all that is in it, measured in cells
    let world = Entity()
    let camera = Entity()
    var rig = Camera()
    /// The world, as soon as it can be shown
    private(set) var blocks: BlockWorld?
    var bits: Bits? { blocks?.bits }
    /// There is no maze to be seen.
    var isEmpty: Bool { blocks?.isEmpty ?? true }
    private(set) var shot = Shot(eye: Vector(0, 30, 20), target: .zero, opening: 0.55)

    /// Where the name of the game goes, as parts of the picture
    var titleRoom = CGRect(x: 0.04, y: 0.05, width: 0.46, height: 0.5)
    /// Where the snake on the title is seen, and not hidden by the menu
    private(set) var meadow = Meadow.all
    private(set) var menuTop: Float = 0.71

    private let coat: Coat
    private var title: Title?
    private var numbers: [(entity: Entity, at: Vector, age: Float)] = []

    /// The colour is that of the snake in it.
    init(_ coat: Coat = .green) {
        self.coat = coat
        root.addChild(world)
        world.scale = Vector(repeating: Model.cell)
        #if !os(visionOS)
        root.addChild(camera)
        camera.components.set(PerspectiveCameraComponent(near: 0.3, far: 500, fieldOfViewInDegrees: 32))
        #endif
        root.components.set(BloomComponent(scope: .unbounded))
    }

    /// The second one takes what it can from the first one, as that takes less time and room.
    func prepare(like first: Stage? = nil) async {
        let blocks = BlockWorld(coat)
        blocks.hasGardens = rig.spare > 0
        await blocks.prepare(like: first?.blocks)
        // the picture may have another shape by now
        blocks.hasGardens = rig.spare > 0
        self.blocks = blocks
        world.addChild(blocks.root)
        blocks.root.addChild(blocks.bits.entity)
        root.components.set(blocks.bloom)
        root.components.set(blocks.tones)
        // its first picture may come before the first step of the game
        see(rig.shot)
        guard first == nil else { return }
        let title = blocks.titleSign()
        #if os(visionOS)
        world.addChild(title.letters)
        #else
        title.hang(on: camera)
        #endif
        title.isEnabled = false
        self.title = title
    }

    func fit(aspect: CGFloat, _ covered: Cover) {
        rig.aspect = Float(aspect)
        rig.covered = covered
        blocks?.hasGardens = rig.spare > 0
    }

    #if !os(visionOS)
    func fit(_ plan: Plan) {
        fit(aspect: plan.aspect, plan.covered)
        titleRoom = plan.title
        menuTop = plan.menuTop.map(Float.init) ?? 0.71
        meadow = plan.menuTop == nil ? .all : Camera.meadow(aspect: rig.aspect, above: menuTop)
    }
    #endif

    /// The camera goes with a climb, and shakes after a blow.
    func follow(_ climb: Climb, _ sight: Sight, looking: SIMD2<Float> = .zero, seconds: Float, for time: Float) {
        rig.gate = sight.lightAbove
        let seen = climb.trail.place(min(climb.trail.nose, sight.last))
        rig.follow(seen, looking: looking, isWaiting: climb.phase == .waiting, isLeaving: climb.phase == .leaving, for: time)
        var shot = rig.shot
        let blow = Vector(sin(seconds * 71), sin(seconds * 83), 0) * sight.crash * sight.crash * 0.35
        shot.eye += blow
        shot.target += blow
        see(shot)
    }

    // MARK: Signs

    /// The points for an apple fly up from where it was.
    func pop(_ text: String, at place: Vector) {
        guard let blocks else { return }
        let sign = blocks.sign(text)
        sign.position = place
        blocks.root.addChild(sign)
        numbers.append((sign, place, 0))
    }

    func pops(_ time: Float) {
        for i in numbers.indices {
            numbers[i].age += time
            let age = numbers[i].age, sign = numbers[i].entity
            sign.position = numbers[i].at + Vector(0, 0.8 + age * 1.6, 0)
            #if os(visionOS)
            sign.components.set(BillboardComponent())
            let near: Float = 1
            #else
            sign.orientation = camera.orientation(relativeTo: root)
            // as large on the screen from every camera
            let near = min(1, simd_distance(shot.eye, sign.position) * tan(shot.opening / 2) / 11)
            #endif
            let size = smooth(age / 0.12) * (1 - smooth((age - 0.6) / 0.3))
            sign.scale = Vector(repeating: max(0.01, size) * 0.17 * near)
        }
        for number in numbers where number.age >= 0.9 { number.entity.removeFromParent() }
        numbers.removeAll { $0.age >= 0.9 }
    }

    /// The name of the game. On a screen it hangs in front of the camera, where there is room for it.
    func showTitle(_ isShown: Bool, seconds: Float) {
        guard let title else { return }
        title.isEnabled = isShown
        guard isShown else { return }
        #if os(visionOS)
        title.letters.position = Vector(0, 6.2, -11)
        title.letters.scale = Vector(repeating: 0.62)
        #else
        let far: Float = 24, high = 2 * tan(shot.opening / 2) * far, wide = high * rig.aspect
        // it is 27 wide and 15 high, and a little more with its edge and when it turns
        let size = min(Float(titleRoom.width) * wide / 30.5, Float(titleRoom.height) * high / 16.5)
        let side = Float(0.5 - titleRoom.midX)
        title.place(
            at: Vector((Float(titleRoom.midX) - 0.5) * wide, (0.5 - Float(titleRoom.midY)) * high, -far), scale: size,
            orientation: simd_quatf(angle: 0.05 * sin(seconds * 0.6) + side * 0.3, axis: Vector(0, 1, 0)) * simd_quatf(angle: 0.03 * sin(seconds * 0.43), axis: Vector(1, 0, 0)))
        #endif
    }

    #if os(visionOS)
    private var isThere: Float = 0

    /// In a room there is no curtain: the model itself goes and comes.
    func fade(_ isDark: Bool, _ time: Float) {
        isThere = clamp(isThere + (isDark ? -time / 0.22 : time / 0.4))
        world.components.set(OpacityComponent(opacity: isThere))
    }
    #endif

    func see(_ shot: Shot) {
        self.shot = shot
        #if os(visionOS)
        // there is no camera that can go up the stairs, so the tower comes down
        world.position = -rig.climbed * Model.cell
        #else
        camera.look(at: shot.target, from: shot.eye, relativeTo: root)
        camera.components[PerspectiveCameraComponent.self]?.fieldOfViewInDegrees = shot.opening * 180 / .pi
        #endif
    }
}
