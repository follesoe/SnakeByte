import SnakeByteArt
import SnakeByteKit
import simd

/// On the roof, above the last maze
@MainActor struct Ending {
    private(set) var roof = Roof()
    /// Where the camera comes from
    var begin: Shot
    private var nextBurst = Roof.arrival + 0.4

    /// The snake comes up through the gate of the last maze.
    init(on stage: Stage) {
        let lower = Vector(0, -World.rise, World.next)
        begin = stage.shot
        begin.eye += lower
        begin.target += lower
        stage.rig.enter(climbing: true)
        stage.bits?.clear()
        stage.blocks?.showRoof()
        // that is where it goes on
        Task { [blocks = stage.blocks] in await blocks?.build(maze: 1) }
    }

    /// How many of the words can be read by now
    var words: Int { roof.age < Roof.arrival + 1 ? 0 : roof.age < Roof.arrival + 3 ? 1 : roof.age < Roof.arrival + 9 ? 2 : 3 }

    /// Returns whether the snake has arrived in this moment.
    mutating func draw(_ sight: inout Sight, on stage: Stage, for time: Float) -> Bool {
        let before = roof.age
        roof.frame(time)
        if roof.age >= nextBurst {
            stage.bits?.burst(Bits.Kind.rockets.randomElement()!)
            nextBurst = roof.age + .random(in: 0.35...0.95)
        }
        sight.seconds += time
        sight.way = roof
        sight.nose = roof.nose
        sight.end = roof.end
        sight.first = -1
        sight.lightBelow = max(0, 1 - roof.age / 5)
        sight.entrance = clamp((roof.end - 0.9) / 1)
        sight.exit = 0
        stage.rig.follow(roof.place(roof.nose), looking: .zero, isWaiting: true, isLeaving: false, for: time)
        stage.see(Camera.roof(age: roof.age, from: begin, aspect: stage.rig.aspect))
        return before < Roof.arrival && roof.age >= Roof.arrival
    }
}
