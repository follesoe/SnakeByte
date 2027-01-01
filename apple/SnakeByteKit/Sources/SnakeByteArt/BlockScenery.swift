import SnakeByteKit
import simd

/// What grows, lies and flows around the mazes of blocks
extension BlockFloor {
    /// The surface of the water and of the lava
    static let surface: Float = -0.22
    /// Water and lava come down from terrace to terrace so many cells beside the maze.
    static let falls: ClosedRange<Float> = 4...6

    // MARK: Water and lava

    /// How far from its shore this cell is, or nothing when there is land. It does not depend on the maze: a river goes on from
    /// one terrace to the next.
    static func depth(_ x: Int, _ y: Int, _ zone: BlockZone) -> Float? {
        guard let flood = zone.flood, x < 1 || x > Maze.width else { return nil }
        let far = Float(x < 1 ? 1 - x : x - Maze.width), side: Float = x < 1 ? 0 : 2.4, row = Float(y)
        guard far > 1 else { return nil }
        // room for only a little of it, so there is no shore
        if beside < 6 { return far }
        let isFall = falls.contains(far) && (y <= 2 || y >= Maze.height - 1)
        var depth: Float
        if zone.isDeck {
            depth = far - 1
        } else if flood.isLava {
            depth = 1.9 - abs(far - 5.2 - 1.6 * sin(row * 0.38 + side))
        } else {
            depth = far - 2.6 - 1.1 * sin(row * 0.42 + side) - 0.6 * sin(row * 1.1 + side)
        }
        if isFall { depth = max(depth, 1.2) }
        return depth > 0 ? depth : nil
    }

    mutating func flow(_ x: Int, _ y: Int, _ depth: Float, _ zone: BlockZone) {
        guard let flood = zone.flood else { return }
        let at = World.middle(Cell(x, y)), group = Int(dice(x, y, 21) * 2.99), shade = dice(x, y, 22)
        let colour = depth < 1 ? flood.shades.0 : depth < 2.6 ? Boxes.between(flood.shades.1, flood.shades.0, shade * 0.25) : Boxes.between(flood.shades.2, flood.shades.1, shade * 0.4)
        // its bed, for the moments when it is lower
        ground.box(at + Vector(-0.5, -0.52, -0.5), at + Vector(0.5, -0.5, 0.5), flood.shades.2, .top)
        waves[group].box(at + Vector(-0.5, -0.5, -0.5), at + Vector(0.5, BlockFloor.surface, 0.5), colour, side: Boxes.between(colour, flood.shades.2, 0.5))
        let what = dice(x, y, 23), top = at + Vector(0, BlockFloor.surface, 0)
        if flood.isLava {
            // a black piece swims in it
            if what < 0.10 { floats.stand(top, Vector(0.5, 0.11, 0.42), 0x40353a) }
        } else if zone.isDeck {
            if what < 0.26 {
                lily(top + Vector(dice(x, y, 24) - 0.5, 0, dice(x, y, 25) - 0.5) * 0.2, zone, hasFlower: what < 0.11, dice(x, y, 26))
            } else if what < 0.36 {
                reeds(top, zone, x, y)
            }
        } else if depth > 1.6 && what < 0.022 {
            // a rock in the surf
            let wide = 0.46 + 0.3 * shade, aside = Vector(0.3 * shade - 0.15, 0, 0.12)
            waves[group].stand(top, Vector(0.94, 0.03, 0.80), flood.shades.0)
            scenery.stand(at + Vector(0, -0.5, 0) + aside, Vector(wide, 0.56 + 0.3 * shade, wide * 0.8), 0xb8a890, side: 0x8f8068)
            scenery.stand(at + Vector(-0.22, -0.5, -0.16) + aside, Vector(0.34, 0.40, 0.30), 0xa89880, side: 0x80725c)
        } else if depth > 1 && what > 0.93 {
            floats.stand(top, Vector(0.7, 0.08, 0.16), 0xe8fffc)
        }
    }

    private mutating func lily(_ at: Vector, _ zone: BlockZone, hasFlower: Bool, _ dice: Float) {
        // a round leaf with a piece missing
        floats.stand(at, Vector(0.74, 0.11, 0.50), zone.leaves.0, side: zone.leaves.1)
        floats.stand(at + Vector(0.06, 0, 0), Vector(0.46, 0.118, 0.74), zone.leaves.0, side: zone.leaves.1)
        guard hasFlower else { return }
        let colour = zone.flowers[Int(dice * 1.99)]
        floats.stand(at + Vector(0.02, 0.118, 0), Vector(0.36, 0.09, 0.36), colour)
        floats.stand(at + Vector(0.02, 0.20, 0), Vector(0.24, 0.10, 0.24), Boxes.between(colour, 0xffffff, 0.4))
        floats.stand(at + Vector(0.02, 0.30, 0), Vector(0.10, 0.05, 0.10), zone.flowers[2])
    }

    private mutating func reeds(_ at: Vector, _ zone: BlockZone, _ x: Int, _ y: Int) {
        for i in 0..<4 {
            let high = 0.7 + 0.8 * dice(x, y, 60 + i), place = at + Vector(Float(i & 1) * 0.36 - 0.18 + dice(x, y, 64 + i) * 0.12, -0.2, Float(i >> 1) * 0.34 - 0.17)
            scenery.stand(place, Vector(0.08, high, 0.08), zone.leaves.0, side: zone.leaves.1)
            if i != 2 { scenery.stand(place + Vector(0, high, 0), Vector(0.14, 0.26, 0.14), zone.trunk, .all) }
        }
    }

    // MARK: On the land beside a maze

    /// Whether something larger grows here
    mutating func plant(_ x: Int, _ y: Int, _ zone: BlockZone, _ salt: Int, far: Float? = nil, share: Float = 1) -> Bool {
        // more of them further out
        let far = far ?? Float(x < 1 ? 1 - x : x - Maze.width), chance = dice(x, y, salt + 11) / share, at = World.middle(Cell(x, y))
        let kind = dice(x, y, salt + 12), tall = dice(x, y, salt + 13)
        if zone.plant == .tulips { return garden(at, far, y, zone, kind, tall) { dice(x, y, salt + 70 + $0) } }
        // there is not much land between the wall and the water of the island
        guard chance < (zone.plant == .palm ? 0.26 : 0.10 + 0.028 * far) else { return false }
        if kind < 0.13 && zone.plant != .rock {
            // a stone
            let colours: (UInt32, UInt32, UInt32, UInt32) =
                zone.isNight ? (0x6d64a6, 0x544b8a, 0x7b72b6, 0x5d5496) : zone.isDark ? (0x4a6a74, 0x35505a, 0x587a84, 0x40606a) : (0xb4b8c2, 0x8d93a1, 0xc4c8d0, 0x9a9fac)
            scenery.stand(at, Vector(0.7, 0.36, 0.6), colours.0, side: colours.1)
            scenery.stand(at + Vector(0.12, 0.36, -0.05), Vector(0.34, 0.16, 0.32), colours.2, side: colours.3)
            return true
        }
        switch zone.plant {
        case .palm:
            if kind < 0.24 { parasol(at, tall) } else { palm(at, tall, zone, lean: kind < 0.62 ? 1 : -1) }
        case .tree: tree(at, tall, zone.leaves, zone.trunk)
        case .cactus:
            let high = 0.8 + 0.7 * tall
            scenery.stand(at, Vector(0.34, high, 0.34), zone.leaves.0, side: zone.leaves.1)
            for side: Float in tall > 0.5 ? [-1, 1] : [1] {
                let arm = high * (side > 0 ? 0.42 : 0.55)
                scenery.stand(at + Vector(side * 0.27, arm, 0), Vector(0.24, 0.20, 0.22), zone.leaves.0, side: zone.leaves.1, .all)
                scenery.stand(at + Vector(side * 0.38, arm, 0), Vector(0.20, 0.52, 0.22), zone.leaves.0, side: zone.leaves.1, .all)
            }
            if tall > 0.6 { scenery.stand(at + Vector(0, high, 0), Vector(0.18, 0.10, 0.18), 0xff7fa8) }
        case .rock:
            // black needles, and small ones with a fire in them
            if kind < 0.24 {
                scenery.stand(at, Vector(0.86, 0.34, 0.86), zone.leaves.0, side: zone.leaves.1)
                scenery.stand(at + Vector(0, 0.34, 0), Vector(0.60, 0.30, 0.60), zone.leaves.0, side: zone.leaves.1)
                lamps.stand(at + Vector(0, 0.64, 0), Vector(0.34, 0.05, 0.34), zone.flowers[1], side: zone.flowers[0])
            } else {
                var high: Float = 0
                for i in 0..<(tall > 0.6 ? 4 : tall > 0.25 ? 3 : 2) {
                    let wide = 0.92 - 0.22 * Float(i), step = 0.44 + 0.36 * tall
                    scenery.stand(at + Vector((kind - 0.6) * 0.16 * Float(i), high, 0.05 * Float(i)), Vector(wide, step, wide), i & 1 == 0 ? zone.leaves.0 : 0x5a4e54, side: zone.leaves.1)
                    high += step
                }
            }
        case .pine:
            let trunk: Float = 0.28, layers = 2 + Int(tall * 2.4)
            scenery.stand(at, Vector(0.24, trunk, 0.24), zone.trunk, [.north, .south, .west, .east])
            for i in 0..<layers {
                let wide = 1.02 - 0.24 * Float(i), place = at + Vector(0, trunk + Float(i) * 0.46, 0)
                scenery.stand(place, Vector(wide, 0.34, wide), zone.leaves.0, side: zone.leaves.1, .all)
                scenery.stand(place + Vector(0, 0.34, 0), Vector(wide - 0.10, 0.12, wide - 0.10), 0xffffff, side: 0xdfeaf8)
            }
        case .crystal:
            if kind < 0.45 {
                // a pillar of stone
                for i in 0..<(tall > 0.5 ? 3 : 2) {
                    let wide = 0.88 - 0.24 * Float(i)
                    scenery.stand(at + Vector(0, Float(i) * 0.5, 0), Vector(wide, 0.5, wide), zone.leaves.0, side: zone.leaves.1)
                }
            } else {
                let colour = zone.flowers[Int(kind * 97) % 3], dark = Boxes.between(colour, 0x10182c, 0.42), high = 0.7 + 1.3 * tall
                crystal(at, 0.40, high, colour, dark)
                crystal(at + Vector(0.30, 0, 0.16), 0.24, high * 0.52, colour, dark)
                crystal(at + Vector(-0.27, 0, 0.22), 0.20, high * 0.38, colour, dark)
            }
        case .tower:
            if tall < 0.45 {
                // a lamp
                scenery.stand(at, Vector(0.14, 0.9, 0.14), 0x2a2446)
                lamps.stand(at + Vector(0, 0.9, 0), Vector(0.30, 0.30, 0.30), 0xffc23c)
                scenery.stand(at + Vector(0, 1.2, 0), Vector(0.40, 0.08, 0.40), 0x2a2446, .all)
            } else {
                let high = 1.0 + 1.6 * tall
                scenery.stand(at, Vector(0.90, high, 0.90), zone.leaves.0, side: zone.leaves.1)
                for (dx, dz) in [(-0.35, -0.35), (0.35, -0.35), (-0.35, 0.35), (0.35, 0.35)] as [(Float, Float)] {
                    scenery.stand(at + Vector(dx, high, dz), Vector(0.24, 0.22, 0.24), 0x7a70b8, side: zone.leaves.0)
                }
                for i in 0..<Int(high / 0.8) {
                    lamps.stand(at + Vector(i & 1 == 0 ? -0.16 : 0.18, 0.45 + Float(i) * 0.72, 0.45), Vector(0.17, 0.26, 0.03), 0xffc23c, .standing)
                }
            }
        case .reeds, .tulips: return false
        }
        return true
    }

    private mutating func tree(_ at: Vector, _ tall: Float, _ leaves: (UInt32, UInt32), _ wood: UInt32) {
        let trunk = 0.35 + 0.25 * tall, layers = tall > 0.66 ? 3 : tall > 0.25 ? 2 : 1
        scenery.stand(at, Vector(0.26, trunk, 0.26), wood, [.north, .south, .west, .east])
        for i in 0..<layers {
            let wide: Float = i & 1 == 1 ? 0.84 : 0.94
            scenery.stand(at + Vector(0, trunk + Float(i) * 0.62, 0), Vector(wide, 0.62, wide), leaves.0, side: i & 1 == 1 ? leaves.0 : leaves.1, .all)
        }
    }

    mutating func palm(_ at: Vector, _ tall: Float, _ zone: BlockZone, lean: Float) {
        // the trunk leans over a little more with each piece
        let pieces = 3 + Int(tall * 2.6), long = 0.39 + 0.07 * (tall * 7.3).truncatingRemainder(dividingBy: 1)
        var top = at
        for i in 0..<pieces {
            scenery.stand(top, Vector(0.24, long, 0.24), zone.trunk, side: i & 1 == 0 ? zone.trunk : 0x9a6838)
            top += Vector(lean * 0.05 * Float(i + 1), long, 0)
        }
        // leaves to all sides that hang down at their ends
        for (i, way) in ([Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 0, 1), Vector(0, 0, -1)] as [Vector]).enumerated() {
            let across = Vector(abs(way.z), 0, abs(way.x)), lift = Float(i) * 0.02 + 0.017 * tall
            for (from, to, high, wide) in [(0.0, 0.62, 0.0, 0.34), (0.56, 0.98, -0.14, 0.30), (0.92, 1.16, -0.34, 0.20)] as [(Float, Float, Float, Float)] {
                let middle = top + way * (from + to) / 2 + Vector(0, high + lift, 0)
                scenery.stand(middle, abs(way) * (to - from) + across * wide + Vector(0, 0.12, 0), zone.leaves.0, side: zone.leaves.1, .all)
            }
        }
        scenery.stand(top + Vector(0, 0.05, 0), Vector(0.32, 0.15, 0.32), 0x62cc58, side: zone.leaves.1, .all)
        for x: Float in [-0.14, 0.15] { scenery.stand(top + Vector(x, -0.19, 0.16), Vector(0.16, 0.16, 0.16), 0x6a4326, .all) }
    }

    private mutating func parasol(_ at: Vector, _ tall: Float) {
        let colour: UInt32 = tall < 0.35 ? 0xf0384c : tall < 0.7 ? 0x2f8fe0 : 0xff8a3c
        scenery.stand(at, Vector(0.07, 0.95, 0.07), 0xf4f0e4)
        for x in 0..<5 {
            // stripes, and lower at the sides
            let isEdge = x == 0 || x == 4
            scenery.stand(at + Vector(Float(x - 2) * 0.24, isEdge ? 0.80 : 0.90, 0), Vector(0.24, 0.12, isEdge ? 0.74 : 0.96), x & 1 == 0 ? colour : 0xffffff, side: x & 1 == 0 ? Boxes.between(colour, 0, 0.2) : 0xd8dce8, .all)
        }
        // a towel
        scenery.stand(at + Vector(0.1, 0, 0.30), Vector(0.80, 0.035, 0.36), 0xffe27a, side: 0xe0b84c)
    }

    /// Rows of tulips, one colour after the other, with grass between them
    private mutating func garden(_ at: Vector, _ far: Float, _ y: Int, _ zone: BlockZone, _ kind: Float, _ tall: Float, _ dice: (Int) -> Float) -> Bool {
        let row = (y + 2) / 3, isPath = y % 3 == 0
        if far < 2 { return false }
        if isPath || far > 9 {
            guard kind < (isPath ? 0.07 : 0.34) else { return false }
            // a cherry tree in blossom
            tree(at, tall, tall < 0.5 ? (0xffb4d4, 0xf08cb8) : (0xffffff, 0xf4d4e4), zone.trunk)
            return true
        }
        let colour = zone.flowers[(row + (at.x < 0 ? 0 : 3)) % zone.flowers.count]
        ground.stand(at, Vector(1, 0.05, 0.98), 0x7a5a3a, side: 0x5f4429)
        for i in 0..<4 {
            let place = at + Vector(Float(i & 1) * 0.48 - 0.24 + (dice(i) - 0.5) * 0.10, 0.05, Float(i >> 1) * 0.48 - 0.24 + (dice(i + 4) - 0.5) * 0.10), stalk = 0.14 + 0.10 * dice(i + 8)
            scenery.stand(place, Vector(0.30, 0.10, 0.10), zone.leaves.0, side: zone.leaves.1)
            scenery.stand(place, Vector(0.07, stalk, 0.07), zone.leaves.1, [.north, .south, .west, .east])
            scenery.stand(place + Vector(0, stalk, 0), Vector(0.25, 0.22, 0.25), Boxes.between(colour, 0xffffff, 0.12 * dice(i + 12)), side: Boxes.between(colour, 0x401028, 0.16))
        }
        return true
    }

    /// It tapers off to its point, and shines by itself.
    mutating func crystal(_ at: Vector, _ wide: Float, _ high: Float, _ colour: UInt32, _ dark: UInt32) {
        lamps.stand(at, Vector(wide, high * 0.72, wide), colour, side: dark)
        lamps.stand(at + Vector(0, high * 0.72, 0), Vector(wide * 0.62, high * 0.28, wide * 0.62), Boxes.between(colour, 0xffffff, 0.45), side: colour)
    }

    /// Something small on the ground beside a maze or on the steps
    mutating func small(_ at: Vector, _ zone: BlockZone, _ chance: Float) {
        let colour = zone.flowers[Int(chance * 1000) % zone.flowers.count]
        switch zone.plant {
        case .rock:
            scenery.stand(at, Vector(0.24, 0.12, 0.20), 0x6a5c62, side: zone.leaves.1)
        case .crystal:
            crystal(at, 0.12, 0.30, colour, Boxes.between(colour, 0x10182c, 0.42))
        case .palm:
            // a shell or a star of the sea
            scenery.stand(at, Vector(0.24, 0.05, 0.10), colour)
            scenery.stand(at, Vector(0.10, 0.06, 0.24), colour)
        default:
            scenery.stand(at, Vector(0.06, 0.16, 0.06), zone.leaves.1)
            scenery.stand(at + Vector(0, 0.16, 0), Vector(0.16, 0.10, 0.16), colour)
        }
    }

    // MARK: On the walls

    /// Something on a block of the wall. The edge of the block stays free around it, or it looks like a hole in the wall from above.
    mutating func grow(_ at: Vector, _ zone: BlockZone, _ dice: (Int) -> Float) {
        /// Nine places that are not in a row
        func place(_ i: Int) -> Vector { at + Vector(Float(i % 3 - 1) * 0.22 + (dice(i) - 0.5) * 0.10, 0, Float(i / 3 - 1) * 0.22 + (dice(i + 10) - 0.5) * 0.10) }
        switch zone.growth {
        case .flower:
            // one large flower on its leaves
            walls.stand(at, Vector(0.72, 0.105, 0.26), zone.cover.0, side: zone.coverSide)
            walls.stand(at, Vector(0.26, 0.115, 0.72), zone.cover.1, side: zone.coverSide)
            let colour = zone.flowers[Int(dice(1) * 1.99)]
            walls.stand(at, Vector(0.42, 0.17, 0.20), colour, side: Boxes.between(colour, 0x401028, 0.2))
            walls.stand(at, Vector(0.20, 0.18, 0.42), colour, side: Boxes.between(colour, 0x401028, 0.2))
            walls.stand(at, Vector(0.12, 0.24, 0.12), 0xffd23c)
        case .grass:
            let turf: Float = 0.08, flower = Int(dice(30) * 17.9)
            walls.stand(at, Vector(0.74, turf, 0.74), zone.cover.0, side: zone.coverSide)
            for i in 0..<9 {
                let foot = place(i) + Vector(0, turf, 0)
                if i == flower {
                    walls.stand(foot, Vector(0.06, 0.16, 0.06), zone.coverSide)
                    walls.stand(foot + Vector(0, 0.16, 0), Vector(0.20, 0.08, 0.20), zone.flowers[i % zone.flowers.count], .all)
                } else if dice(i + 20) < 0.75 {
                    walls.stand(foot, Vector(0.08, 0.07 + 0.13 * dice(i + 20), 0.08), zone.cover.1, side: zone.cover.0)
                }
            }
        case .blossoms:
            // on every second place, so that they do not reach into each other
            for i in stride(from: 0, to: 9, by: 2) where dice(i + 20) < 0.62 {
                let colour = zone.flowers[Int(dice(i + 30) * 3.99)]
                walls.stand(place(i), Vector(0.19, 0.17 + 0.006 * Float(i), 0.19), colour, side: Boxes.between(colour, 0x401028, 0.2))
            }
        case .cactus:
            let foot = at + Vector(0, 0.035, 0), side: Float = dice(1) < 0.5 ? -1 : 1
            walls.stand(foot, Vector(0.26, 0.40, 0.26), zone.cover.1, side: zone.cover.0)
            walls.stand(foot + Vector(side * 0.20, 0.13, 0), Vector(0.18, 0.12, 0.16), zone.cover.1, side: zone.cover.0, .all)
            walls.stand(foot + Vector(side * 0.25, 0.13, 0), Vector(0.14, 0.24, 0.15), zone.cover.1, side: zone.cover.0, .all)
            walls.stand(foot + Vector(0, 0.40, 0), Vector(0.16, 0.08, 0.16), zone.flowers[1], side: zone.flowers[1])
        case .leaves:
            for i in 0..<9 where dice(i + 20) < 0.8 {
                // some lie on others, and none as high as another
                walls.stand(place(i) + Vector(0, 0.035, 0), Vector(0.17, 0.03 + 0.008 * Float(i * 5 % 9), 0.17), dice(i + 30) < 0.5 ? zone.cover.0 : zone.cover.1, side: zone.coverSide)
            }
        case .lava:
            // it glows through a crack
            lamps.stand(at, Vector(0.62, 0.045, 0.26), zone.cover.0, side: zone.coverSide)
            lamps.stand(at + Vector((dice(1) - 0.5) * 0.3, 0, 0), Vector(0.24, 0.055, 0.62), zone.cover.0, side: zone.coverSide)
            lamps.stand(at + Vector((dice(1) - 0.5) * 0.3, 0, (dice(2) - 0.5) * 0.06), Vector(0.14, 0.065, 0.16), zone.cover.1, side: zone.cover.0)
        case .snow:
            walls.stand(at, Vector(0.78, 0.10, 0.78), zone.cover.0, side: zone.coverSide)
            walls.stand(at + Vector(dice(1) - 0.5, 0.10, dice(2) - 0.5) * Vector(0.24, 1, 0.24), Vector(0.46, 0.08, 0.46), zone.cover.1, side: zone.coverSide)
        case .crystals:
            let colour = zone.flowers[Int(dice(3) * 1.99)], dark = Boxes.between(colour, 0x10182c, 0.42)
            crystal(at + Vector(-0.10, 0, -0.08), 0.22, 0.44, colour, dark)
            crystal(at + Vector(0.17, 0, 0.02), 0.16, 0.28, colour, dark)
            crystal(at + Vector(-0.02, 0, 0.21), 0.14, 0.20, colour, dark)
        }
    }
}

// MARK: Terraces without a maze

extension BlockFloor {
    /// What one sees above and below the maze where there is much height to spare: a path from stairs to stairs, a pond, and
    /// whatever grows in this world. The snake is never here.
    public static func garden(zone number: Int, isAbove: Bool) -> BlockFloor {
        var floor = BlockFloor()
        floor.layOut(.all[number], salt: (isAbove ? 211 : 389) + number * 17, side: (number & 1 == 0) == isAbove ? -1 : 1)
        // the steps down here belong to the maze above them
        if isAbove { floor.bank(.all[number], from: World.z(1) - 0.5, y: 0) }
        return floor
    }

    private mutating func layOut(_ zone: BlockZone, salt: Int, side: Float) {
        let left = 1 - BlockFloor.beside, right = Maze.width + BlockFloor.beside, all = 1...Maze.width
        isLava = zone.flood?.isLava ?? false
        drift = zone.flood == nil ? 0 : zone.isDeck ? 0.09 : 0.3
        ground.box(
            Vector(World.x(Float(left)) - 0.5, BlockFloor.deep, World.z(1) - 0.5), Vector(World.x(Float(right)) + 0.5, -0.5, World.z(Float(Maze.height)) + 0.5),
            zone.earth.0, side: zone.earth.1, [.south, .west, .east])
        // there is a pond even where no water is around the mazes
        var wet = zone
        if wet.flood == nil { wet.flood = zone.pond }
        // the path is of the ground that the mazes have, or of earth where that would not be seen
        let slabs = zone.ground.0 != zone.beside.0 && zone.plant != .palm ? zone.ground : (Boxes.between(zone.earth.0, zone.beside.0, 0.42), Boxes.between(zone.earth.0, zone.beside.0, 0.30))
        for y in 1...Maze.height {
            // it goes to the one side and to the other between the stairs
            let t = Float(y - 1) / Float(Maze.height - 1), path = Float(Maze.door) + side * 3.4 * sin(t * 2 * .pi) * smooth(min(t, 1 - t) * 6)
            for x in left...right {
                let at = World.middle(Cell(x, y)), isLight = (x + y) & 1 == 0, fromPath = abs(Float(x) - path), isPath = fromPath < 1.25
                // how far it is from the middle of the pond, and 1 is its shore. A lake has one on each side.
                func reach(_ side: Float, _ row: Float) -> Float {
                    let across = (Float(x) - Float(Maze.door) - side * 8.5) / 5.2, down = (Float(y) - row) / 4.6
                    return (across * across + down * down).squareRoot() + 0.12 * sin(Float(x) * 1.3 + Float(y) * 0.9)
                }
                let shore = zone.isDeck ? min(reach(side, 12.5), reach(-side, 7)) : reach(side, 12.5)
                if let depth = all.contains(x) ? (shore < 1 && !isPath ? 0.35 + (1 - shore) * 3.4 : nil) : BlockFloor.depth(x, y, zone) {
                    flow(x, y, depth, all.contains(x) ? wet : zone)
                    continue
                }
                let colours = isPath ? slabs : zone.beside
                ground.box(at + Vector(-0.5, -0.5, -0.5), at + Vector(0.5, 0, 0.5), isLight ? colours.0 : colours.1, .standing)
                if fromPath < 2.2 { continue }
                // they stand together in some places, and there is a glade between them
                let grove = 0.5 + 0.5 * sin(Float(x) * 0.62 + Float(salt)) * sin(Float(y) * 0.55 + Float(salt) * 0.7)
                if shore > 1.1, plant(x, y, zone, salt, far: 2 + fromPath * 0.62, share: mix(0.12, 0.95, smooth(grove, from: 0.3, to: 0.72))) { continue }
                let chance = dice(x, y, salt + 1)
                if chance < 0.12 { small(at + Vector(dice(x, y, 2) - 0.5, 0, dice(x, y, 3) - 0.5) * 0.6, zone, chance) }
            }
            if y % 6 == 3 {
                // lamps beside the path
                for way: Float in [-1, 1] {
                    let at = Vector(World.x(path.rounded() + way * 2), 0, World.z(Float(y)))
                    scenery.stand(at, Vector(0.16, 0.95, 0.16), zone.wall)
                    lamps.stand(at + Vector(0, 0.95, 0), Vector(0.32, 0.32, 0.32), 0xffc23c, .standing)
                    scenery.stand(at + Vector(0, 1.26, 0), Vector(0.44, 0.09, 0.44), zone.wall, .all)
                }
            }
        }
    }
}

private extension BlockZone {
    /// The water of a pond where the mazes have none beside them
    var pond: Flood {
        switch plant {
        case .pine: Flood(shades: (0xf2f9ff, 0xb8dcf4, 0x9accee), isLava: false)
        case .crystal: Flood(shades: (0x4ce0f0, 0x2a9cb4, 0x1c6c88), isLava: false)
        case .tower: Flood(shades: (0x8f84d8, 0x5a6cc8, 0x3c4aa0), isLava: false)
        default: Flood(shades: (0xb4ecf0, 0x5cc4e4, 0x3a9fd0), isLava: false)
        }
    }
}
