import SnakeByteKit
import Testing
import simd

@testable import SnakeByteArt

/// A flat face of a box: where it is, which way it looks, and its colour
private struct Face {
    let axis: Int, isUp: Bool, depth: Float, low: SIMD2<Float>, high: SIMD2<Float>, colour: SIMD2<Float>

    static func all(_ shape: Shape) -> [Face] {
        stride(from: 0, to: shape.vertices.count, by: 4).map { first in
            let corners = shape.vertices[first..<first + 4].map(\.position), normal = shape.vertices[first].normal
            let axis = abs(normal.x) > 0.5 ? 0 : abs(normal.y) > 0.5 ? 1 : 2, others = [[1, 2], [0, 2], [0, 1]][axis]
            let flat = corners.map { SIMD2($0[others[0]], $0[others[1]]) }
            return Face(
                axis: axis, isUp: normal[axis] > 0, depth: corners[0][axis], low: flat.reduce(flat[0], simd_min), high: flat.reduce(flat[0], simd_max),
                colour: shape.vertices[first].uv)
        }
    }

    /// Pairs in different colours that lie in the same place and look the same way: the graphics chip can't tell which one is in front.
    static func fights(_ faces: [Face]) -> [(Face, Face)] {
        let near: Float = 0.003
        var rows: [SIMD3<Int>: [Face]] = [:], found: [(Face, Face)] = []
        for face in faces { rows[SIMD3(face.axis, face.isUp ? 1 : 0, Int((face.depth / 0.02).rounded())), default: []].append(face) }
        for (key, row) in rows {
            let next = rows[key &+ SIMD3(0, 0, 1)] ?? []
            for (i, a) in row.enumerated() {
                for b in row[(i + 1)...] + next where a.colour != b.colour && abs(a.depth - b.depth) < near {
                    let common = simd_min(a.high, b.high) - simd_max(a.low, b.low)
                    if common.x > 0.004 && common.y > 0.004 { found.append((a, b)) }
                }
            }
        }
        return found
    }
}

/// The world of blocks
struct BlockTests {
    @Test("No two surfaces fight for the same place", arguments: 1...Maze.count + 1)
    func surfaces(maze: Int) {
        let isRoof = maze > Maze.count, floor = BlockFloor(maze: maze, zone: BlockZone.number(of: maze), isRoof: isRoof)
        var faces: [Face] = []
        for boxes in [floor.ground, floor.walls, floor.scenery, floor.lamps, floor.floats] + floor.waves { faces += Face.all(boxes.shape) }
        if !isRoof {
            var gate = Shape()
            gate.add(BlockThings.gate, at: World.middle(Maze.entrance))
            for shape in [BlockThings.gate, BlockThings.carpet(rows: BlockThings.carpetRows(maze: maze)), BlockThings.signals(isOpen: true)] { gate.add(shape, at: World.middle(Maze.exit)) }
            faces += Face.all(gate)
        }
        let fights = Face.fights(faces)
        let places = fights.prefix(9).map { a, b in "\(["x", "y", "z"][a.axis])=\(a.depth) \(simd_max(a.low, b.low)) to \(simd_min(a.high, b.high))" }
        #expect(fights.isEmpty, "\(fights.count) places, like \(places.joined(separator: "; "))")
    }

    @Test("The steps up from one world to the next do not flicker", arguments: 0..<BlockZone.all.count)
    func steps(zone: Int) {
        let floor = BlockFloor.landing(zone: zone), fights = Face.fights([floor.ground, floor.scenery, floor.lamps].flatMap { Face.all($0.shape) })
        #expect(fights.isEmpty, "\(fights.count)")
    }

    @Test("There are ten worlds with three mazes each, from the green meadow to the castle")
    func worlds() {
        #expect((1...Maze.count).map(BlockZone.number) == (0..<10).flatMap { [$0, $0, $0] })
        #expect(BlockZone.all.map(\.name) == ["Meadow", "Tropical island", "Flower garden", "Desert", "Lily lake", "Autumn forest", "Volcano", "Snow and ice", "Crystal cave", "Castle at night"])
        #expect(BlockZone.number(of: 0) == 0 && BlockZone.number(of: Maze.count + 1) == 9)
    }

    @Test("Water and lava stay outside of the maze", arguments: 1...Maze.count)
    func floods(maze: Int) {
        let zone = BlockZone.number(of: maze), floor = BlockFloor(maze: maze, zone: zone), waves = floor.waves.flatMap(\.shape.vertices)
        #expect(waves.isEmpty == (BlockZone.all[zone].flood == nil))
        #expect(waves.allSatisfy { abs($0.position.x) > Float(Maze.width) / 2 + 0.9 })
        #expect(floor.floats.shape.vertices.allSatisfy { abs($0.position.x) - floor.drift > Float(Maze.width) / 2 + 0.6 })
        #expect(floor.isLava == (BlockZone.all[zone].name == "Volcano"))
    }

    @Test("The walls stand out from the ground, and the snake from both", arguments: 0..<BlockZone.all.count)
    func contrast(zone: Int) {
        func light(_ colour: UInt32) -> Float {
            let parts = [16, 8, 0].map { pow(Float(colour >> $0 & 255) / 255, 2.2) }
            return 0.2126 * parts[0] + 0.7152 * parts[1] + 0.0722 * parts[2] + 0.05
        }
        func apart(_ a: UInt32, _ b: UInt32) -> Float {
            simd_distance(Vector(Float(a >> 16 & 255), Float(a >> 8 & 255), Float(a & 255)), Vector(Float(b >> 16 & 255), Float(b >> 8 & 255), Float(b & 255)))
        }
        let zone = BlockZone.all[zone]
        for ground in [zone.ground.0, zone.ground.1] {
            let ratio = max(light(zone.cap), light(ground)) / min(light(zone.cap), light(ground))
            #expect(ratio > 1.4, "\(zone.name): \(ratio)")
        }
        for colour in [zone.cap, zone.field, zone.ground.0, zone.ground.1] { #expect(apart(colour, 0x5ed23c) > 80, "\(zone.name): \(apart(colour, 0x5ed23c))") }
    }

    @Test("The snake, the apples and the arrow do not flicker either")
    func things() {
        func head(_ eye: (Float) -> Shape) -> Shape {
            var head = BlockThings.head()
            for side: Float in [-1, 1] { head.add(eye(side), at: BlockThings.eyePlace(side)) }
            return head
        }
        // the pieces of the body reach into each other
        var body = Shape()
        for i in 0..<4 { body.add(BlockThings.piece(isDark: i & 1 == 1), at: Vector(0, 0, Float(i) * 0.80)) }
        let things = ["awake": head { BlockThings.eye($0) }, "on the icon": head { BlockThings.eye($0, fromFront: true) }, "blinking": head { _ in BlockThings.lid() }, "body": body, "apple": BlockThings.apple, "tongue": BlockThings.tongue, "arrow": BlockThings.arrow]
        for (name, shape) in things {
            let fights = Face.fights(Face.all(shape)).map { a, b in "\(["x", "y", "z"][a.axis])=\(a.depth) \(simd_max(a.low, b.low)) to \(simd_min(a.high, b.high))" }
            #expect(fights.isEmpty, "\(name): \(fights.joined(separator: "; "))")
        }
    }

    @Test("An eye has one pupil from every side")
    func pupils() {
        for side: Float in [-1, 1] {
            let faces = Face.all(BlockThings.eye(side)), white = faces[0].colour
            #expect(Set(faces.filter { $0.colour != white }.map { "\($0.axis) \($0.isUp)" }).count == faces.filter { $0.colour != white }.count)
        }
    }

    @Test("What grows on a wall leaves the edge of the block free", arguments: 1...Maze.count)
    func growth(maze: Int) {
        let zone = BlockZone.number(of: maze), plain = [BlockZone.all[zone].cap, BlockZone.all[zone].field, BlockZone.all[zone].wall].map(Boxes.uv)
        let tops = Face.all(BlockFloor(maze: maze, zone: zone).walls.shape).filter { $0.axis == 1 && $0.isUp && !plain.contains($0.colour) }
        for top in tops {
            let middle = (top.low + top.high) / 2, block = (middle - 0.5).rounded(.toNearestOrAwayFromZero) + 0.5
            #expect(all(block - 0.42 .<= top.low) && all(top.high .<= block + 0.42), "\(top.low) to \(top.high)")
        }
    }

    @Test("Nothing stands in the way in and the way out, or on the carpet", arguments: 1...Maze.count)
    func doors(maze: Int) {
        let tops = Face.all(BlockFloor(maze: maze, zone: BlockZone.number(of: maze)).walls.shape).filter { $0.axis == 1 && $0.isUp }
        let rows = BlockThings.carpetRows(maze: maze)
        for cell in [Maze.entrance] + (0...rows).map({ Cell(Maze.door, 1 + $0) }) {
            let middle = SIMD2(World.middle(cell).x, World.middle(cell).z)
            #expect(!tops.contains { all($0.low .< middle + 0.4) && all(middle - 0.4 .< $0.high) }, "\(cell)")
        }
        #expect(rows >= 1)
    }

    @Test("Nobody can look through a wall from above", arguments: 1...Maze.count)
    func closed(maze: Int) {
        let walls = Maze.walls(maze).subtracting([Maze.entrance, Maze.exit]), tops = Face.all(BlockFloor(maze: maze, zone: BlockZone.number(of: maze)).walls.shape).filter { $0.axis == 1 && $0.isUp }
        var holes: [Cell] = []
        for cell in walls {
            let middle = SIMD2(World.middle(cell).x, World.middle(cell).z)
            // in the gap between its cap and the next one
            for way in [SIMD2(1, 0), SIMD2(0, 1)] where walls.contains(Cell(cell.x + way.x, cell.y + way.y)) {
                let gap = middle + SIMD2<Float>(way) * 0.499
                if !tops.contains(where: { all($0.low .<= gap) && all(gap .<= $0.high) }) { holes.append(cell) }
            }
        }
        #expect(holes.isEmpty)
    }
}
