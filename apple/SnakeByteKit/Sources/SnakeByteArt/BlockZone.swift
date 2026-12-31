import SnakeByteKit
import simd

/// One of the ten worlds on the way up, with three mazes in each. It begins in a green meadow, and ends at a castle in
/// the night. The walls always stand out from the ground, so that a maze is easy to read everywhere.
public struct BlockZone: Sendable {
    enum Plant: Sendable { case palm, tree, tulips, cactus, reeds, rock, pine, crystal, tower }
    /// What grows or lies on some blocks of the walls
    enum Growth: Sendable { case flower, grass, blossoms, cactus, leaves, lava, snow, crystals }
    /// What a block of the wall looks like from above
    enum Top: Sendable { case field, stems, hedge }

    /// Water or lava beside the maze. The snake never gets there.
    struct Flood: Sendable {
        /// At the shore, a little further out, and where it is deep
        let shades: (UInt32, UInt32, UInt32)
        let isLava: Bool
    }

    public let name: String
    /// Two shades of the ground in the maze and of the land beside it, and the earth below
    public let ground: (UInt32, UInt32), beside: (UInt32, UInt32), earth: (UInt32, UInt32)
    /// Boards instead of squares
    var isDeck = false
    var flood: Flood?
    /// The top of a wall, the field in the middle of it, and its sides
    public let cap: UInt32
    let field: UInt32, wall: UInt32
    var top = Top.field
    /// Two shades of what grows on it and its side, and how much of it there is
    let growth: Growth, cover: (UInt32, UInt32), coverSide: UInt32, howOften: Float
    let plant: Plant, leaves: (UInt32, UInt32), trunk: UInt32
    let flowers: [UInt32]
    /// The mountain from far away, where this world is
    let hill: UInt32
    /// The sky above and at the horizon
    public let sky: (high: Vector, low: Vector)
    public let sun: Vector, sunlight: Float, daylight: Float
    /// In the dark the lamps and the snake give light. At night there are stars as well.
    public var isDark = false, isNight = false

    /// The one that this maze is in
    public static func number(of maze: Int) -> Int { (min(max(maze, 1), Maze.count) - 1) * all.count / Maze.count }

    public static let all: [BlockZone] = [
        BlockZone(
            name: "Meadow",
            ground: (0xb9e36b, 0xadda5f), beside: (0xb9e36b, 0xadda5f), earth: (0x9c6b3f, 0x85582f),
            cap: 0xc9824a, field: 0xdd9c60, wall: 0x8a4d2a,
            growth: .grass, cover: (0x4f9f30, 0x8fe04e), coverSide: 0x2c6a1c, howOften: 0.07,
            plant: .tree, leaves: (0x4fae3a, 0x3f9634), trunk: 0x7a4c2c, flowers: [0xffffff, 0xffe04a, 0xff8fc0],
            hill: 0xb9e36b,
            sky: (Vector(0.20, 0.52, 0.95), Vector(0.66, 0.88, 1.0)), sun: Vector(1, 0.95, 0.84), sunlight: 1, daylight: 1),
        BlockZone(
            name: "Tropical island",
            ground: (0xf8e4b2, 0xf0d49a), beside: (0xf8e0a8, 0xf0d292), earth: (0xe8c080, 0xd4a868),
            flood: Flood(shades: (0xb4f4ee, 0x45d6de, 0x1fa9d6), isLava: false),
            cap: 0xa87230, field: 0xd8b452, wall: 0x643e1a, top: .stems,
            growth: .flower, cover: (0x3fae4a, 0x62cc58), coverSide: 0x23803a, howOften: 0.07,
            plant: .palm, leaves: (0x46b84c, 0x2f9440), trunk: 0xb27c48, flowers: [0xff5f8f, 0xffffff, 0xffa63a],
            hill: 0xfbe2ac,
            sky: (Vector(0.10, 0.50, 0.95), Vector(0.62, 0.92, 1.0)), sun: Vector(1, 0.96, 0.86), sunlight: 1.05, daylight: 1),
        BlockZone(
            name: "Flower garden",
            ground: (0xffecdc, 0xfbdecc), beside: (0xa6dc6c, 0x98d060), earth: (0x9a6a48, 0x835638),
            cap: 0x2a7a4c, field: 0x34885a, wall: 0x16482e, top: .hedge,
            growth: .blossoms, cover: (0x34885a, 0x3a9660), coverSide: 0x1d5a38, howOften: 0.42,
            plant: .tulips, leaves: (0x58b848, 0x3f9a3a), trunk: 0x7a5238, flowers: [0xff5a86, 0xffffff, 0xffd23c, 0xc77af0, 0xff8a3c, 0xf0384c],
            hill: 0xf4a6c4,
            sky: (Vector(0.26, 0.56, 0.96), Vector(0.94, 0.88, 0.98)), sun: Vector(1, 0.95, 0.90), sunlight: 1, daylight: 1),
        BlockZone(
            name: "Desert",
            ground: (0xf6dfa2, 0xf0d590), beside: (0xf6dfa2, 0xf0d590), earth: (0xdca765, 0xc48f50),
            cap: 0xe2703c, field: 0xf08a52, wall: 0xa8431f,
            growth: .cactus, cover: (0x3fa35a, 0x54bd6e), coverSide: 0x2a7a42, howOften: 0.06,
            plant: .cactus, leaves: (0x3fa35a, 0x2f8a4c), trunk: 0x2f8a4c, flowers: [0xffffff, 0xff7fa8],
            hill: 0xf0c070,
            sky: (Vector(0.16, 0.50, 0.90), Vector(1.0, 0.90, 0.70)), sun: Vector(1, 0.94, 0.80), sunlight: 1.2, daylight: 1.15),
        BlockZone(
            name: "Lily lake",
            ground: (0xeccb9c, 0xe0bc8a), beside: (0x9ad67a, 0x8cc96c), earth: (0x8a7450, 0x746040), isDeck: true,
            flood: Flood(shades: (0x86dccc, 0x4bb9bd, 0x2f93ac), isLava: false),
            cap: 0x2a8f94, field: 0x4fb8b4, wall: 0x17555c,
            growth: .grass, cover: (0x5fa83a, 0xa4e05c), coverSide: 0x35701f, howOften: 0.08,
            plant: .reeds, leaves: (0x5cb84a, 0x3f963c), trunk: 0x7a4e2c, flowers: [0xffa8d0, 0xffffff, 0xffe27a],
            hill: 0x57c0c0,
            sky: (Vector(0.30, 0.62, 0.90), Vector(0.86, 0.97, 0.92)), sun: Vector(1, 0.97, 0.88), sunlight: 1, daylight: 1),
        BlockZone(
            name: "Autumn forest",
            ground: (0xdcbb6c, 0xd3b061), beside: (0xdcbb6c, 0xd3b061), earth: (0x8a5a35, 0x744a2a),
            cap: 0x8e93a8, field: 0xa8adc0, wall: 0x545a70,
            growth: .leaves, cover: (0xe8641e, 0xffb52e), coverSide: 0xa03e14, howOften: 0.10,
            plant: .tree, leaves: (0xee8a2e, 0xd96a22), trunk: 0x5c3a24, flowers: [0xe2502c, 0xffc23c],
            hill: 0xdc9a4a,
            sky: (Vector(0.42, 0.52, 0.80), Vector(1.0, 0.74, 0.48)), sun: Vector(1, 0.86, 0.66), sunlight: 1.4, daylight: 1.1),
        BlockZone(
            name: "Volcano",
            ground: (0xb6a49e, 0xa99690), beside: (0x5a4e54, 0x50454b), earth: (0x40353a, 0x33292e),
            flood: Flood(shades: (0xe8480e, 0xff7d14, 0xffb52a), isLava: true),
            cap: 0x3a3238, field: 0x50464e, wall: 0x1d171b,
            growth: .lava, cover: (0xff7d14, 0xffc23c), coverSide: 0xe8480e, howOften: 0.09,
            plant: .rock, leaves: (0x4a4046, 0x352c32), trunk: 0x2a2226, flowers: [0xff7d14, 0xffb52a],
            hill: 0x8a6a66,
            sky: (Vector(0.20, 0.12, 0.22), Vector(1.0, 0.46, 0.22)), sun: Vector(1, 0.80, 0.62), sunlight: 1.35, daylight: 1.2),
        BlockZone(
            name: "Snow and ice",
            ground: (0xdde8f7, 0xcbdcf0), beside: (0xdde8f7, 0xcbdcf0), earth: (0x9fb6d2, 0x86a0c0),
            cap: 0x58ace4, field: 0x82c8f4, wall: 0x2f74b4,
            growth: .snow, cover: (0xf2f7ff, 0xffffff), coverSide: 0xa8c4e4, howOften: 0.24,
            plant: .pine, leaves: (0x2f7f6a, 0x276c5c), trunk: 0x6a4a34, flowers: [0xc8dcf2],
            hill: 0xdde8f7,
            sky: (Vector(0.36, 0.48, 0.86), Vector(0.98, 0.80, 0.86)), sun: Vector(1, 0.94, 0.92), sunlight: 1.25, daylight: 1.15),
        BlockZone(
            name: "Crystal cave",
            ground: (0x4c717c, 0x426570), beside: (0x3c5a64, 0x344f58), earth: (0x26404a, 0x1e343c),
            cap: 0x62c4cc, field: 0x9aeaea, wall: 0x2a7480,
            growth: .crystals, cover: (0xd46cf0, 0xf4b4ff), coverSide: 0x9a3cc4, howOften: 0.09,
            plant: .crystal, leaves: (0x3c5a64, 0x2a434c), trunk: 0x22363e, flowers: [0xd46cf0, 0x4ce0f0, 0x7a7cff],
            hill: 0x6cc8d2,
            sky: (Vector(0.012, 0.035, 0.05), Vector(0.05, 0.17, 0.20)), sun: Vector(0.72, 0.95, 1), sunlight: 1.0, daylight: 1.0, isDark: true),
        BlockZone(
            name: "Castle at night",
            ground: (0x574f8a, 0x4e467f), beside: (0x574f8a, 0x4e467f), earth: (0x2f2a52, 0x272345),
            cap: 0xa99be0, field: 0xc2b6f2, wall: 0x6457a0,
            growth: .grass, cover: (0x62d2ba, 0xc4fff0), coverSide: 0x2f8a7a, howOften: 0.05,
            plant: .tower, leaves: (0x57508c, 0x48417a), trunk: 0x3a2f55, flowers: [0x7f74c0],
            hill: 0x9d93d8,
            sky: (Vector(0.025, 0.03, 0.12), Vector(0.16, 0.12, 0.36)), sun: Vector(0.72, 0.80, 1), sunlight: 0.95, daylight: 1.0, isDark: true, isNight: true),
    ]
}
