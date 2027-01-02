import SnakeByteKit
import simd

/// Things made of boxes, where each side has one colour. All colours are in one picture, and a side points at its own.
public struct Boxes: Sendable {
    public var shape = Shape()

    public init() {}

    static let palette = SIMD2(256, 128)

    /// Every colour with 5 bits for red, green and blue
    public static let colours = Picture(width: palette.x, height: palette.y) { x, y in
        let number = y * palette.x + x
        return SIMD4(Float(number >> 10 & 31), Float(number >> 5 & 31), Float(number & 31), 31) / 31
    }

    static func uv(_ hex: UInt32) -> SIMD2<Float> {
        func bits(_ shift: UInt32) -> Int { Int((Float(hex >> shift & 255) / 255 * 31).rounded()) }
        let number = bits(16) << 10 | bits(8) << 5 | bits(0)
        // the pictures begin at the bottom
        return SIMD2((Float(number % palette.x) + 0.5) / Float(palette.x), 1 - (Float(number / palette.x) + 0.5) / Float(palette.y))
    }

    public struct Sides: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let top = Sides(rawValue: 1), bottom = Sides(rawValue: 2), north = Sides(rawValue: 4), south = Sides(rawValue: 8)
        public static let west = Sides(rawValue: 16), east = Sides(rawValue: 32)
        /// All that one sees of something that stands on the ground
        public static let standing: Sides = [.top, .north, .south, .west, .east]
        public static let all: Sides = [.standing, .bottom]
    }

    public mutating func box(_ low: Vector, _ high: Vector, _ colour: UInt32, side: UInt32? = nil, _ sides: Sides = .standing) {
        let top = Boxes.uv(colour), beside = Boxes.uv(side ?? colour), a = low, b = high
        func at(_ x: Float, _ y: Float, _ z: Float) -> Vector { Vector(x, y, z) }
        if sides.contains(.top) { shape.quad(at(a.x, b.y, b.z), at(b.x, b.y, b.z), at(b.x, b.y, a.z), at(a.x, b.y, a.z), uv: top) }
        if sides.contains(.bottom) { shape.quad(at(a.x, a.y, a.z), at(b.x, a.y, a.z), at(b.x, a.y, b.z), at(a.x, a.y, b.z), uv: beside) }
        if sides.contains(.south) { shape.quad(at(a.x, a.y, b.z), at(b.x, a.y, b.z), at(b.x, b.y, b.z), at(a.x, b.y, b.z), uv: beside) }
        if sides.contains(.north) { shape.quad(at(b.x, a.y, a.z), at(a.x, a.y, a.z), at(a.x, b.y, a.z), at(b.x, b.y, a.z), uv: beside) }
        if sides.contains(.west) { shape.quad(at(a.x, a.y, a.z), at(a.x, a.y, b.z), at(a.x, b.y, b.z), at(a.x, b.y, a.z), uv: beside) }
        if sides.contains(.east) { shape.quad(at(b.x, a.y, b.z), at(b.x, a.y, a.z), at(b.x, b.y, a.z), at(b.x, b.y, b.z), uv: beside) }
    }

    /// Stands on this point, so wide, high and deep.
    public mutating func stand(_ at: Vector, _ size: Vector, _ colour: UInt32, side: UInt32? = nil, _ sides: Sides = .standing) {
        box(at - Vector(size.x / 2, 0, size.z / 2), at + Vector(size.x / 2, size.y, size.z / 2), colour, side: side, sides)
    }
}

/// One maze on a terrace of the mountain
public struct BlockFloor: Sendable {
    /// How much of the mountain there is beside a maze: up to the edges of the widest screen that has the numbers above the maze
    #if os(visionOS)
    static let beside = 2
    static let deep: Float = -1.6
    #else
    static let beside = 15
    static let deep: Float = -14
    #endif

    public var ground = Boxes(), walls = Boxes(), scenery = Boxes()
    /// Things that shine by themselves
    public var lamps = Boxes()
    public var lights: [Vector] = []
    /// Water or lava, in three parts that go up and down one after the other
    public var waves = [Boxes](repeating: Boxes(), count: 3)
    /// What floats on it, and how far it is carried to each side
    public var floats = Boxes()
    public internal(set) var drift: Float = 0
    public internal(set) var isLava = false

    /// The walls around the roof
    private static let frame: Set<Cell> = {
        var cells = Set<Cell>()
        for x in 1...Maze.width { cells.formUnion([Cell(x, 1), Cell(x, Maze.height)]) }
        for y in 1...Maze.height { cells.formUnion([Cell(1, y), Cell(Maze.width, y)]) }
        cells.remove(Cell(Maze.door, Maze.height))
        return cells
    }()

    /// Shadows in the corners between the floor and the walls, for a picture that lies on the whole floor
    public static func corners(maze: Int, isRoof: Bool = false, perCell: Int = 20) -> Picture {
        let walls = isRoof ? frame : Maze.walls(maze), wide = Maze.width + 2
        var there = [Bool](repeating: false, count: wide * (Maze.height + 2))
        for wall in walls { there[wall.y * wide + wall.x] = true }
        return Picture(width: Maze.width * perCell, height: Maze.height * perCell) { [there] px, py in
            let x = (Float(px) + 0.5) / Float(perCell) + 0.5, y = (Float(py) + 0.5) / Float(perCell) + 0.5
            let column = Int(x.rounded()), row = Int(y.rounded())
            var dark: Float = 0
            for j in max(1, row - 1)...min(Maze.height, row + 1) {
                for i in max(1, column - 1)...min(Maze.width, column + 1) where there[j * wide + i] {
                    let dx = max(0, abs(x - Float(i)) - 0.5), dy = max(0, abs(y - Float(j)) - 0.5)
                    dark = max(dark, exp(-(dx * dx + dy * dy).squareRoot() * 4.6))
                }
            }
            return SIMD4(0, 0, 0, 0.62 * dark)
        }
    }

    init() {}

    public init(maze: Int, zone number: Int, isRoof: Bool = false) {
        let zone = BlockZone.all[number], salt = maze &* 97
        // the rules have a brick in the way in and the way out while they are shut, and here there is a gate
        let cells = isRoof ? BlockFloor.frame : Maze.walls(maze).subtracting([Maze.entrance, Maze.exit])
        let left = 1 - BlockFloor.beside, right = Maze.width + BlockFloor.beside
        isLava = zone.flood?.isLava ?? false
        // leaves have a stalk
        drift = zone.flood == nil ? 0 : zone.isDeck ? 0.09 : 0.3

        // the ground as one box with squares on it
        ground.box(
            Vector(World.x(Float(left)) - 0.5, BlockFloor.deep, World.z(1) - 0.5), Vector(World.x(Float(right)) + 0.5, -0.5, World.z(Float(Maze.height)) + 0.5),
            zone.earth.0, side: zone.earth.1, [.south, .west, .east])
        for y in 1...Maze.height {
            for x in left...right {
                let at = World.middle(Cell(x, y)), isLight = (x + y) & 1 == 0
                let inside = 1...Maze.width ~= x
                if !inside, let depth = BlockFloor.depth(x, y, zone) {
                    flow(x, y, depth, zone)
                    continue
                }
                // the land around a maze is of another colour in some worlds, but not right beside the wall
                let colours = inside || x == 0 || x == Maze.width + 1 ? zone.ground : zone.beside
                if zone.isDeck {
                    // two boards, and no two next to each other are the same
                    for i in 0..<2 {
                        let tone = Boxes.between(isLight ? colours.0 : colours.1, 0x8a5a30, 0.11 * dice(x / 2, y * 2 + i, 41)), z = Float(i) * 0.5 - 0.5
                        ground.box(at + Vector(-0.5, -0.5, z), at + Vector(0.5, 0, z + 0.5), tone, side: zone.earth.0, inside ? sides(x, y, left, right) : .standing)
                    }
                } else {
                    ground.box(at + Vector(-0.5, -0.5, -0.5), at + Vector(0.5, 0, 0.5), isLight ? colours.0 : colours.1, zone.flood != nil && !inside ? .standing : sides(x, y, left, right))
                }
                if inside && cells.contains(Cell(x, y)) { continue }
                if !inside && x != 0 && x != Maze.width + 1 && plant(x, y, zone, salt) { continue }
                // a little of something here and there
                let chance = dice(x, y, salt + 1)
                if chance < (inside ? 0.05 : 0.12) {
                    let place = at + Vector(dice(x, y, 2) - 0.5, 0, dice(x, y, 3) - 0.5) * 0.6
                    if !inside {
                        small(place, zone, chance)
                    } else if !zone.isDeck {
                        ground.stand(place, Vector(0.12, 0.03, 0.12), isLight ? zone.ground.1 : zone.ground.0, .top)
                        ground.stand(place + Vector(0.17, 0, 0.09), Vector(0.09, 0.02, 0.09), isLight ? zone.ground.1 : zone.ground.0, .top)
                    }
                }
            }
        }
        for y in 1...Maze.height {
            for x in 1...Maze.width where cells.contains(Cell(x, y)) {
                // a post stands in each corner
                let isCorner = (x == 1 || x == Maze.width) && (y == 1 || y == Maze.height)
                if !isCorner { wall(x, y, cells, zone, salt) }
            }
        }
        posts(zone, isRoof: isRoof)
        if !isRoof { bank(zone, from: World.z(1) - 0.5, y: 0) }
    }

    private func sides(_ x: Int, _ y: Int, _ left: Int, _ right: Int) -> Boxes.Sides {
        var sides: Boxes.Sides = .top
        if x == left { sides.insert(.west) }
        if x == right { sides.insert(.east) }
        if y == Maze.height { sides.insert(.south) }
        if y == 1 { sides.insert(.north) }
        return sides
    }

    private func height(_ x: Int, _ y: Int, _ zone: BlockZone, _ salt: Int) -> Float {
        let isFront = y == Maze.height, isFrame = isFront || y == 1 || x == 1 || x == Maze.width
        // low in front, so that it does not hide what is behind it
        var high: Float = isFront ? 0.42 : isFrame ? 0.74 : 0.62
        if zone.isNight && isFrame && (x + y) & 1 == 0 { high += isFront ? 0.14 : 0.24 }
        return high + (dice(x, y, salt + 5) - 0.5) * 0.03
    }

    private mutating func wall(_ x: Int, _ y: Int, _ cells: Set<Cell>, _ zone: BlockZone, _ salt: Int) {
        let at = World.middle(Cell(x, y)), high = height(x, y, zone, salt)
        func isWall(_ dx: Int, _ dy: Int) -> Bool { cells.contains(Cell(x + dx, y + dy)) }
        let inset: Float = 0.045
        // a dark foot, a cap that stands out over it, and a lighter field. The foot is closed, or one sees the grass between two caps.
        walls.box(
            at + Vector(isWall(-1, 0) ? -0.5 : -0.5 + inset, 0, isWall(0, -1) ? -0.5 : -0.5 + inset),
            at + Vector(isWall(1, 0) ? 0.5 : 0.5 - inset, high - 0.2, isWall(0, 1) ? 0.5 : 0.5 - inset), zone.wall)
        walls.box(at + Vector(-0.49, high - 0.2, -0.49), at + Vector(0.49, high, 0.49), zone.cap, .all)
        // mortar up to the next ones
        for way in [Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 0, 1), Vector(0, 0, -1)] where isWall(Int(way.x), Int(way.z)) {
            let top = min(high, height(x + Int(way.x), y + Int(way.z), zone, salt)) - 0.03
            let gap = at + way * 0.495, half = way.x != 0 ? Vector(0.005, 0, 0.485) : Vector(0.485, 0, 0.005)
            walls.box(gap - half + Vector(0, high - 0.2, 0), gap + half + Vector(0, max(high - 0.2, top), 0), zone.wall)
        }
        let isGatepost = (y == 1 || y == Maze.height) && abs(x - Maze.door) == 1
        let isPlain = dice(x, y, salt + 7) >= zone.howOften || isGatepost, top = at + Vector(0, high, 0)
        switch zone.top {
        case .field:
            // turf and snow cover it
            if isPlain || ![.grass, .snow].contains(zone.growth) { walls.stand(top, Vector(0.70, 0.035, 0.70), zone.field) }
        case .stems:
            // four canes of bamboo that were cut off
            for i in 0..<4 {
                let place = top + Vector(Float(i & 1) * 0.42 - 0.21, 0, Float(i >> 1) * 0.42 - 0.21)
                walls.stand(place, Vector(0.35, 0.05 + 0.012 * Float(i), 0.35), zone.field, side: zone.cap)
                walls.stand(place + Vector(0, 0.05 + 0.012 * Float(i), 0), Vector(0.13, 0.006, 0.13), zone.wall, .top)
            }
        case .hedge:
            for i in 0..<4 {
                let place = top + Vector(Float(i & 1) * 0.44 - 0.22, 0, Float(i >> 1) * 0.44 - 0.22), tone = dice(x, y, salt + 30 + i)
                walls.stand(place, Vector(0.39, 0.04 + 0.08 * tone + 0.004 * Float(i), 0.39), Boxes.between(zone.cap, zone.cover.1, tone), side: zone.cap)
            }
        }
        if !isPlain { grow(top, zone) { dice(x, y, salt + 40 + $0) } }
    }

    /// Beside the way in and the way out
    private mutating func posts(_ zone: BlockZone, isRoof: Bool) {
        for y in [1, Maze.height] where !(isRoof && y == 1) {
            for x in [Maze.door - 1, Maze.door + 1] {
                let at = World.middle(Cell(x, y)), high: Float = y == 1 ? 1.25 : 0.72
                walls.stand(at, Vector(0.80, high, 0.80), zone.cap, side: zone.wall)
                walls.stand(at + Vector(0, high, 0), Vector(0.98, 0.16, 0.98), zone.field, side: zone.cap, .all)
                lamp(at + Vector(0, high + 0.16, 0), 0.40, zone)
            }
        }
        for x in [1, Maze.width] {
            for y in [1, Maze.height] {
                let at = World.middle(Cell(x, y)), high: Float = y == 1 ? 1.1 : 0.72
                walls.stand(at, Vector(1, high, 1), zone.cap, side: zone.wall)
                walls.stand(at + Vector(0, high, 0), Vector(0.66, 0.10, 0.66), zone.field)
            }
        }
    }

    private mutating func lamp(_ at: Vector, _ size: Float, _ zone: BlockZone) {
        lamps.stand(at + Vector(0, 0.02, 0), Vector(size, size, size) * 0.86, 0xffc23c, .standing)
        walls.stand(at + Vector(0, size * 0.90, 0), Vector(size, 0.08, size), zone.wall, .all)
        lights.append(at + Vector(0, size / 2, 0))
    }

    /// Three steps up to the next terrace, and the stairs through them. Water and lava come down on both sides.
    mutating func bank(_ zone: BlockZone, from: Float, y: Float) {
        let left = 1 - BlockFloor.beside, right = Maze.width + BlockFloor.beside, door = World.x(Float(Maze.door))
        let far = (left: World.x(Float(left)) - 0.5, right: World.x(Float(right)) + 0.5)
        // where something falls down, from the left to the right
        let hasFalls = zone.flood != nil && BlockFloor.beside > 6
        let falls = !hasFalls ? [] : [
            (World.x(1 - BlockFloor.falls.upperBound) - 0.5, World.x(1 - BlockFloor.falls.lowerBound) + 0.5),
            (World.x(Float(Maze.width) + BlockFloor.falls.lowerBound) - 0.5, World.x(Float(Maze.width) + BlockFloor.falls.upperBound) + 0.5),
        ]
        let land = hasFalls
            ? [(far.left, falls[0].0), (falls[0].1, door - 0.8), (door + 0.8, falls[1].0), (falls[1].1, far.right)]
            : [(far.left, door - 0.8), (door + 0.8, far.right)]
        for step in 0..<3 {
            let top = y + Float(step + 1), z = from - Float(step)
            for (from, to) in land {
                ground.box(Vector(from, top - 1, z - 1), Vector(to, top - 0.24, z), zone.earth.0, side: zone.earth.1, [.south, .east, .west])
                ground.box(Vector(from, top - 0.24, z - 1), Vector(to, top, z), zone.beside.0, side: zone.beside.1, [.top, .south, .east, .west])
            }
            for (from, to) in falls { fall(from, to, top, z, step, zone) }
            for x in left...right where abs(x - Maze.door) > 1 {
                let middle = World.x(Float(x)), chance = dice(x, step, 31), at = Vector(middle, top, z - 0.55)
                if falls.contains(where: { $0.0 < middle && middle < $0.1 }) { continue }
                if zone.plant == .palm && step == 0 && chance < 0.10 {
                    // only down here, so that they do not reach over the wall of the maze above
                    palm(at, chance * 6, zone, lean: chance < 0.05 ? 1 : -1)
                } else if chance < 0.10 {
                    scenery.stand(at, Vector(0.62, 0.36, 0.56), zone.leaves.0, side: zone.leaves.1)
                } else if chance < 0.24 {
                    small(at, zone, chance)
                }
            }
        }
        let steps = 9
        for step in 0..<steps {
            let top = y + World.rise * Float(step + 1) / Float(steps), depth = World.stairs / Float(steps), z = from - Float(step) * depth
            ground.box(
                Vector(door - 0.8, top - 1.2, z - depth), Vector(door + 0.8, top, z), step & 1 == 0 ? zone.field : zone.cap, side: zone.wall, [.top, .south])
        }
    }

    private mutating func fall(_ from: Float, _ to: Float, _ top: Float, _ z: Float, _ step: Int, _ zone: BlockZone) {
        guard let flood = zone.flood else { return }
        var fall = Boxes()
        let high = top + BlockFloor.surface
        fall.box(Vector(from, high - 1, z - 1), Vector(to, high, z), flood.shades.1, side: Boxes.between(flood.shades.1, flood.shades.0, 0.45), [.top, .south])
        // stripes that go down, and foam where it lands
        for i in 0..<3 {
            let x = from + 0.5 + Float(i) + (dice(step, i, 33) - 0.5) * 0.5, wide = 0.16 + 0.16 * dice(step, i, 34)
            fall.box(Vector(x - wide, high - 1, z - 0.02), Vector(x + wide, high + 0.02, z + 0.04), flood.shades.0, [.top, .south, .east, .west])
            fall.box(Vector(x - 0.34, high - 1.02, z), Vector(x + 0.34, high - 0.90 + 0.05 * dice(step, i, 35), z + 0.30), Boxes.between(flood.shades.0, 0xffffff, flood.isLava ? 0 : 0.5), [.top, .south, .east, .west])
        }
        if flood.isLava { lamps.shape.add(fall.shape) } else { ground.shape.add(fall.shape) }
    }

    /// The steps up to this maze, from the one below
    public static func landing(zone: Int) -> BlockFloor {
        var floor = BlockFloor()
        floor.bank(.all[zone], from: World.z(1) - 0.5 + World.next, y: -World.rise)
        return floor
    }

    /// A terrace where nobody is
    public static func empty(zone: Int) -> BlockFloor { BlockFloor(maze: 1, zone: zone, isRoof: true) }
}

/// The colours of a snake. When two play, the second one is blue.
public struct Coat: Sendable {
    /// From above and from the side, of the lighter and the darker pieces, and what lies on their backs
    let shades: (UInt32, UInt32), dark: (UInt32, UInt32), backs: (UInt32, UInt32)
    /// Its head, its snout, the back of its head, a closed eye, and the lines in its face
    let head: (UInt32, UInt32), snout: UInt32, neck: UInt32, lid: (UInt32, UInt32), line: UInt32
    /// The light that it throws around itself in the dark, and how much it shines by itself. Blue is harder to see there.
    public let light: Vector, glow: Float

    public static let green = Coat(
        shades: (0x35c23f, 0x22a035), dark: (0x1f9e3a, 0x147a30), backs: (0x7be35c, 0x35c23f),
        head: (0x3fd24a, 0x27ad3b), snout: 0x5fe35c, neck: 0x8cf06a, lid: (0x35bd42, 0x229a35), line: 0x14602a,
        light: Vector(0.5, 1, 0.35), glow: 0.10)
    public static let blue = Coat(
        shades: (0x3478ff, 0x2663d3), dark: (0x2362d1, 0x1b4ca1), backs: (0x688dff, 0x3478ff),
        head: (0x3b82ff, 0x296be4), snout: 0x538dff, neck: 0x7595ff, lid: (0x3475f9, 0x265fcb), line: 0x1b3c7f,
        light: Vector(0.4, 0.65, 1), glow: 0.30)
    /// The first and the second player
    public static let all = [green, blue]
}

/// The snake, the apples and all other things that move
public enum BlockThings {
    /// A piece of the body. It looks to the north, and stands on the ground.
    public static func piece(isDark: Bool, _ coat: Coat = .green) -> Shape {
        var boxes = Boxes()
        let (top, side) = isDark ? coat.dark : coat.shades
        // they reach into each other, and a dark one is a little smaller, so that no two sides are in the same place
        let less: Float = isDark ? 0.012 : 0
        boxes.box(Vector(-0.33, 0, -0.42), Vector(0.33, 0.10, 0.42), 0xffe27a, side: 0xf0c850, .all)
        boxes.box(Vector(-0.38 + less, 0.08 + less, -0.44), Vector(0.38 - less, 0.56 - less, 0.44), top, side: side, .all)
        boxes.box(Vector(-0.20, 0.56 - less, -0.30), Vector(0.20, 0.61 - less, 0.30), isDark ? coat.backs.1 : coat.backs.0)
        return boxes.shape
    }

    public static func head(_ coat: Coat = .green) -> Shape {
        var boxes = Boxes()
        let (top, side) = coat.head
        boxes.box(Vector(-0.40, 0, -0.52), Vector(0.40, 0.16, 0.46), 0xffe27a, side: 0xf0c850, .all)
        boxes.box(Vector(-0.47, 0.15, -0.38), Vector(0.47, 0.70, 0.50), top, side: side, .all)
        boxes.box(Vector(-0.38, 0.15, -0.66), Vector(0.38, 0.48, -0.38), coat.snout, side: side, .all)
        // nostrils and a lighter back
        for x: Float in [-0.17, 0.17] { boxes.box(Vector(x - 0.05, 0.48, -0.60), Vector(x + 0.05, 0.492, -0.50), coat.line, .top) }
        boxes.box(Vector(-0.22, 0.70, -0.10), Vector(0.22, 0.75, 0.40), coat.neck)
        return boxes.shape
    }

    /// Where the middle of an eye is on the head, on the right (1) or the left (-1). It stands out a little on each side.
    public static func eyePlace(_ side: Float) -> Vector { Vector(side * 0.35, 0.70, -0.14) }

    /// Around its middle. The pupil is one block that reaches over the edge between the front and the top: with one on each
    /// side of the eye it looks as if it had several. The icon shows it only from the front, and there it is in the middle.
    public static func eye(_ side: Float, fromFront: Bool = false) -> Shape {
        var boxes = Boxes()
        boxes.box(Vector(-0.14, -0.13, -0.16), Vector(0.14, 0.15, 0.13), 0xffffff, .all)
        let middle = side * 0.02
        if fromFront {
            boxes.box(Vector(middle - 0.08, -0.05, -0.18), Vector(middle + 0.08, 0.105, -0.10), 0x16162a, .all)
        } else {
            boxes.box(Vector(middle - 0.08, -0.05, -0.18), Vector(middle + 0.08, 0.17, 0.0), 0x16162a, .all)
        }
        return boxes.shape
    }

    /// The same eye when it is closed
    public static func lid(_ coat: Coat = .green) -> Shape {
        var boxes = Boxes()
        boxes.box(Vector(-0.145, -0.13, -0.165), Vector(0.145, 0.11, 0.135), coat.lid.0, side: coat.lid.1, .all)
        boxes.box(Vector(-0.11, 0.02, -0.18), Vector(0.11, 0.125, -0.10), coat.line, .all)
        return boxes.shape
    }

    public static let tongue: Shape = {
        var boxes = Boxes()
        boxes.box(Vector(-0.05, 0, -0.42), Vector(0.05, 0.05, 0), 0xff4a5c, .all)
        for x: Float in [-0.09, 0.09] { boxes.box(Vector(x - 0.05, 0, -0.58), Vector(x + 0.05, 0.05, -0.42), 0xff4a5c, .all) }
        return boxes.shape
    }()

    /// Around its middle
    public static let apple: Shape = {
        var boxes = Boxes()
        boxes.box(Vector(-0.36, -0.24, -0.28), Vector(0.36, 0.24, 0.28), 0xff3b40, side: 0xe5242f, .all)
        boxes.box(Vector(-0.28, -0.24, -0.36), Vector(0.28, 0.24, 0.36), 0xff3b40, side: 0xe5242f, .all)
        boxes.box(Vector(-0.27, -0.34, -0.27), Vector(0.27, 0.32, 0.27), 0xff5a55, side: 0xf0303a, .all)
        for (x, z) in [(-0.2, 0.365), (0.2, -0.365)] as [(Float, Float)] {
            boxes.box(Vector(x - 0.07, 0.02, z - 0.01), Vector(x + 0.07, 0.18, z + 0.01), 0xffc0b8, .all)
        }
        boxes.box(Vector(-0.05, 0.32, -0.05), Vector(0.05, 0.54, 0.05), 0x7a4a24, .all)
        boxes.box(Vector(0.05, 0.42, -0.09), Vector(0.32, 0.52, 0.09), 0x5fd43c, side: 0x46b52c, .all)
        return boxes.shape
    }()

    /// A barrier in red and white, which one also knows from above
    public static let gate: Shape = {
        var boxes = Boxes()
        for i in 0..<4 {
            let x = -0.375 + Float(i) * 0.25, isRed = i & 1 == 0
            boxes.stand(Vector(x, 0, 0), Vector(0.25, 0.62, 0.52), isRed ? 0xe8402f : 0xffffff, side: isRed ? 0xb92c22 : 0xd4d6e4)
        }
        return boxes.shape
    }()

    /// How many rows in front of the way out are free, but not more than this
    public static func carpetRows(maze: Int, most: Int = 4) -> Int {
        let walls = maze > Maze.count ? [] : Maze.walls(maze)
        return (0..<most).first { walls.contains(Cell(Maze.door, 2 + $0)) } ?? most
    }

    /// Lies from the middle of the open gate to the south, over so many rows.
    public static func carpet(rows: Int) -> Shape {
        var boxes = Boxes()
        let long = Float(rows) + 0.46
        boxes.box(Vector(-0.47, 0, -0.5), Vector(0.47, 0.035, long), 0xffffff, side: 0xd4d6e4)
        boxes.box(Vector(-0.38, 0.035, -0.5), Vector(0.38, 0.045, long - 0.09), 0x2a3266, side: 0x2a3266)
        return boxes.shape
    }

    /// Runs over the carpet to the north.
    public static let chevron: Shape = {
        var boxes = Boxes()
        for i in -2...2 {
            let x = Float(i) * 0.14, z = Float(abs(i)) * 0.12 - 0.24
            boxes.box(Vector(x - 0.07, 0, z), Vector(x + 0.07, 0.03, z + 0.26), 0xffe04a, side: 0xffc23c)
        }
        return boxes.shape
    }()

    /// What shines on the two posts beside the way out, around the middle of the gate: red while it is shut, green when it is open
    public static func signals(isOpen: Bool) -> Shape {
        var boxes = Boxes()
        for x: Float in [-1, 1] {
            boxes.stand(Vector(x, 1.41, 0), Vector(0.42, 0.48, 0.42), isOpen ? 0x5dff4a : 0xff4a3c, side: isOpen ? 0x35d32e : 0xd9281f)
        }
        return boxes.shape
    }

    /// Points to the north, and lies in the air.
    public static let arrow: Shape = {
        var boxes = Boxes()
        for (i, half) in [0.12, 0.36, 0.60, 0.84].enumerated() {
            let z = -0.72 + Float(i) * 0.24
            boxes.box(Vector(-Float(half), 0, z), Vector(Float(half), 0.22, z + 0.24), 0xffd23c, side: 0xe09a1c, .all)
        }
        boxes.box(Vector(-0.30, 0, 0.24), Vector(0.30, 0.22, 0.90), 0xffd23c, side: 0xe09a1c, .all)
        return boxes.shape
    }()

    public static func cloud(_ number: Int) -> Shape {
        var boxes = Boxes()
        let salt = number * 13
        let long = 5 + 5 * dice(1, 1, salt)
        boxes.stand(.zero, Vector(long, 1.4, 3.2), 0xffffff, side: 0xe6f0fb, .all)
        boxes.stand(Vector(-long * 0.12, 0.6, 0.2), Vector(long * 0.55, 1.7, 2.6), 0xffffff, side: 0xe6f0fb, .all)
        boxes.stand(Vector(long * 0.28, 0.2, -0.3), Vector(long * 0.62, 1.1, 4.0), 0xffffff, side: 0xe6f0fb, .all)
        return boxes.shape
    }

    /// The castle, with its middle on the ground
    public static let castle: (still: Shape, lamps: Shape) = {
        var boxes = Boxes(), lamps = Boxes()
        for (x, wide, high) in [(-6.5, 3.6, 8), (6.5, 3.6, 9.5), (0, 9, 6), (-2.6, 3, 12), (2.8, 2.6, 10)] as [(Float, Float, Float)] {
            let z: Float = abs(x) > 4 ? 2 : 0
            boxes.stand(Vector(x, 0, z), Vector(wide, high, wide * 0.8), 0xd6ccf6, side: 0xa99be0)
            boxes.stand(Vector(x, high, z), Vector(wide + 0.8, 0.9, wide * 0.8 + 0.8), 0xe4dcfb, side: 0xc2b6f2, .all)
            for i in 0..<Int(high / 2.6) { lamps.stand(Vector(x - 0.5 + Float(i & 1), 1.4 + Float(i) * 2.4, z + wide * 0.4), Vector(0.6, 1, 0.16), 0xffc23c) }
            if high > 7 {
                for step in 0..<4 {
                    let size = (wide + 0.2) * (1 - Float(step) * 0.24)
                    boxes.stand(Vector(x, high + 0.9 + Float(step) * 0.9, z), Vector(size, 0.9, size * 0.8), 0xf0584a, side: 0xd0402f)
                }
            }
        }
        return (boxes.shape, lamps.shape)
    }()

    /// The whole mountain from far away, with the castle on its top
    public static let mountain: (still: Shape, lamps: Shape) = {
        var boxes = Boxes(), lamps = Boxes()
        let layers = 25
        for i in 0..<layers {
            let zone = BlockZone.all[i * BlockZone.all.count / layers], t = Float(i) / Float(layers), half = 46 * pow(1 - t, 1.25) + 7
            let shift = (dice(i, 3, 5) - 0.5) * 3
            let y = Float(i) * 2.5
            let isNight = zone.isNight
            boxes.box(
                Vector(-half + shift, y - 0.4, -half * 0.7), Vector(half + shift, y + 2.5, half * 0.7), zone.hill,
                side: isNight ? 0x7468b4 : Boxes.between(zone.hill, i & 1 == 0 ? zone.earth.0 : zone.earth.1, 0.6), [.top, .south, .west, .east])
            boxes.box(
                Vector(-half + shift - 0.3, y + 1.8, -half * 0.7), Vector(half + shift + 0.3, y + 2.5, half * 0.7 + 0.3), zone.hill,
                side: Boxes.between(zone.hill, 0, isNight ? 0 : 0.06), [.south, .west, .east, .top, .bottom])
            guard !isNight else { continue }
            if zone.flood?.isLava == true {
                // it runs down in some places
                for j in 0..<5 {
                    let x = (dice(i, j, 9) - 0.5) * 1.8 * half + shift, wide = 1 + 2 * dice(i, j, 10)
                    lamps.box(Vector(x - wide, y - 0.4, half * 0.7), Vector(x + wide, y + 2.6, half * 0.7 + 0.5), 0xff7d14, side: 0xff7d14)
                }
            }
            for j in 0..<Int(half / 3) {
                let x = (dice(i, j, 7) - 0.5) * 2 * (half - 2) + shift, high = 1.6 + 1.8 * dice(i, j, 8)
                boxes.stand(Vector(x, y + 2.5, half * 0.7 - 1.4), Vector(1.6, high, 1.6), zone.leaves.0, side: zone.leaves.1)
                if zone.plant == .pine { boxes.stand(Vector(x, y + 2.5 + high, half * 0.7 - 1.4), Vector(1.3, 0.4, 1.3), 0xffffff, side: 0xe4eef8) }
            }
        }
        let y = Float(layers) * 2.5
        boxes.shape.add(castle.still, at: Vector(0, y, 0))
        lamps.shape.add(castle.lamps, at: Vector(0, y, 0))
        return (boxes.shape, lamps.shape)
    }()

    /// Around the cave, far away
    public static let giants: Shape = {
        var floor = BlockFloor()
        for i in 0..<46 {
            let around = (dice(i, 1, 90) - 0.5) * 3.6, far = 62 + 90 * dice(i, 2, 90), colour = BlockZone.all[8].flowers[i % 3]
            floor.crystal(
                Vector(sin(around) * far, -22 - 10 * dice(i, 3, 90), -cos(around) * far), 2 + 3.4 * dice(i, 4, 90), 14 + 26 * dice(i, 5, 90), Boxes.between(colour, 0x0c2028, 0.45),
                Boxes.between(colour, 0x0c2028, 0.72))
        }
        return floor.lamps.shape
    }()

    /// The moon, with the light from its front
    public static let moon: Shape = {
        var boxes = Boxes()
        for y in 0..<9 {
            for x in 0..<9 {
                let dx = Float(x) - 4, dy = Float(y) - 4
                guard dx * dx + dy * dy < 19 else { continue }
                let isSpot = [SIMD2(3, 5), SIMD2(4, 5), SIMD2(3, 6), SIMD2(6, 3), SIMD2(2, 2), SIMD2(6, 6), SIMD2(5, 2)].contains(SIMD2(x, y))
                boxes.box(Vector(dx - 0.5, dy - 0.5, 0), Vector(dx + 0.5, dy + 0.5, isSpot ? 0.7 : 1), isSpot ? 0xd9d2b8 : 0xfff6d8, side: isSpot ? 0xd9d2b8 : 0xfff6d8, .all)
            }
        }
        return boxes.shape
    }()

    /// Letters that stand, around the middle of the text and 6 high. `under` is the colour behind them.
    public static func letters(_ text: String, colour: UInt32, side: UInt32, under: UInt32, isHeavy: Bool) -> Shape {
        var boxes = Boxes()
        let picture = isHeavy ? Letters.heavy(text) : Letters.blocks(text), rows = isHeavy ? 15 : 7, size = 6 / Float(rows)
        let middle = SIMD2(Float(picture.columns), Float(rows)) / 2, thick: Float = isHeavy ? 1.3 : 0.9, edge: Float = isHeavy ? 0.42 : 0.36
        func isThere(_ x: Int, _ y: Int) -> Bool { picture.blocks.contains(SIMD2(x, y)) }
        for block in picture.blocks {
            let x = (Float(block.x) - middle.x) * size, y = (middle.y - Float(block.y) - 1) * size
            var sides: Boxes.Sides = .south
            if !isThere(block.x, block.y - 1) { sides.insert(.top) }
            if !isThere(block.x, block.y + 1) { sides.insert(.bottom) }
            if !isThere(block.x - 1, block.y) { sides.insert(.west) }
            if !isThere(block.x + 1, block.y) { sides.insert(.east) }
            boxes.box(Vector(x, y, 0), Vector(x + size, y + size, thick), side, side: side, sides.subtracting(.south))
            // lighter at the top
            let t = Float(block.y) / Float(rows - 1)
            boxes.box(Vector(x, y, 0), Vector(x + size, y + size, thick), colour, side: t < 0.5 ? colour : side == colour ? colour : Boxes.between(colour, side, (t - 0.5) * 0.9), .south)
            boxes.box(Vector(x - edge, y - edge * 1.5, -0.8), Vector(x + size + edge, y + size + edge, -0.02), under, .all)
        }
        return boxes.shape
    }

    /// The dark edge around heavy letters as one sees it from the front, flat and where their front is
    public static func edge(_ text: String, colour: UInt32) -> Shape {
        var boxes = Boxes()
        let picture = Letters.heavy(text), size: Float = 6 / 15, middle = SIMD2(Float(picture.columns), 15) / 2, edge: Float = 0.42
        for block in picture.blocks {
            let x = (Float(block.x) - middle.x) * size, y = (middle.y - Float(block.y) - 1) * size
            boxes.box(Vector(x - edge, y - edge, 1.28), Vector(x + size + edge, y + size + edge, 1.3), colour, .south)
        }
        return boxes.shape
    }

    /// How wide heavy letters are
    public static func width(_ text: String) -> Float { Float(Letters.heavy(text).columns) * 6 / 15 }
}

extension Boxes {
    static func between(_ a: UInt32, _ b: UInt32, _ t: Float) -> UInt32 {
        var all: UInt32 = 0
        for shift: UInt32 in [16, 8, 0] { all |= UInt32(mix(Float(a >> shift & 255), Float(b >> shift & 255), clamp(t)).rounded()) << shift }
        return all
    }
}

extension Letters {
    /// Letters of blocks as for a poster: the lines are three blocks wide, and there are 15 rows.
    public static func heavy(_ text: String) -> (blocks: Set<SIMD2<Int>>, columns: Int) {
        var x = 0, all = Set<SIMD2<Int>>()
        for letter in capitals(text) {
            for at in accents(letter) {
                for dy in 0..<3 {
                    for dx in 0..<3 { all.insert(SIMD2(x + Int(at.x) * 2 + dx, Int(at.y) * 2 + dy)) }
                }
            }
            for stroke in strokes(String(letter)) {
                for (a, b) in zip(stroke, stroke.dropFirst()) {
                    let steps = max(1, Int(simd_reduce_max(simd_abs(b - a)) * 2))
                    for i in 0...steps {
                        let at = (a + (b - a) * Float(i) / Float(steps)) * 2
                        for dy in 0..<3 {
                            for dx in 0..<3 { all.insert(SIMD2(x + Int(at.x.rounded()) + dx, Int(at.y.rounded()) + dy)) }
                        }
                    }
                }
            }
            x += Int(width(letter) * 2) + 5
        }
        return (all, max(0, x - 2))
    }
}
