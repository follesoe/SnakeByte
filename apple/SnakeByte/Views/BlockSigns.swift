import SnakeByteArt
import SnakeByteKit
import SwiftUI

/// What the signs are made of: the walls of the maze behind them, as they look in the light there
struct Clay {
    /// The top of a block, the field in the middle of it, and its side
    let cap: Color, field: Color, side: Color
    /// Behind the words
    let inside: Color
    /// Grass, leaves or snow with lighter spots on it, and how much of it there is
    let cover: Color, spots: Color, howOften: Double

    /// One for each world, as in `BlockZone.all`
    static let all = [
        // meadow
        Clay(cap: Color(hex: 0x9d6b3c), field: Color(hex: 0xb68453), side: Color(hex: 0x5a3318), inside: Color(hex: 0x6e4425), cover: Color(hex: 0x47822a), spots: Color(hex: 0x86c24a), howOften: 0.12),
        // tropical island
        Clay(cap: Color(hex: 0x8c6428), field: Color(hex: 0xb8964a), side: Color(hex: 0x4a2f14), inside: Color(hex: 0x664520), cover: Color(hex: 0xd8587e), spots: Color(hex: 0xf6d768), howOften: 0.08),
        // flower garden
        Clay(cap: Color(hex: 0x2c6a40), field: Color(hex: 0x3a8150), side: Color(hex: 0x143a24), inside: Color(hex: 0x1f5034), cover: Color(hex: 0x3a8150), spots: Color(hex: 0xf58cb4), howOften: 0.34),
        // desert
        Clay(cap: Color(hex: 0xb96332), field: Color(hex: 0xce864f), side: Color(hex: 0x713016), inside: Color(hex: 0x8a4222), cover: Color(hex: 0x3a8a50), spots: Color(hex: 0x62b577), howOften: 0.08),
        // lily lake
        Clay(cap: Color(hex: 0x2a7a7e), field: Color(hex: 0x479c9a), side: Color(hex: 0x15464c), inside: Color(hex: 0x1c5a60), cover: Color(hex: 0x578f36), spots: Color(hex: 0x9ccc58), howOften: 0.10),
        // autumn forest
        Clay(cap: Color(hex: 0x82848c), field: Color(hex: 0x9d9ea5), side: Color(hex: 0x3d3f4c), inside: Color(hex: 0x555864), cover: Color(hex: 0xc25a20), spots: Color(hex: 0xe8a63c), howOften: 0.12),
        // volcano
        Clay(cap: Color(hex: 0x443a41), field: Color(hex: 0x5a4e56), side: Color(hex: 0x1c1619), inside: Color(hex: 0x2e262b), cover: Color(hex: 0xd85a14), spots: Color(hex: 0xffb83c), howOften: 0.10),
        // snow and ice
        Clay(cap: Color(hex: 0x71a8db), field: Color(hex: 0x98c2ea), side: Color(hex: 0x41699c), inside: Color(hex: 0x3c6aa2), cover: Color(hex: 0xdfe6f2), spots: Color(hex: 0xffffff), howOften: 0.28),
        // crystal cave
        Clay(cap: Color(hex: 0x47929c), field: Color(hex: 0x78bcc0), side: Color(hex: 0x20525c), inside: Color(hex: 0x1f4a54), cover: Color(hex: 0x47929c), spots: Color(hex: 0xe08cf2), howOften: 0.12),
        // castle at night
        Clay(cap: Color(hex: 0x6c64a6), field: Color(hex: 0x817ab8), side: Color(hex: 0x2a2550), inside: Color(hex: 0x423a72), cover: Color(hex: 0x4a9a8e), spots: Color(hex: 0x8fd6c8), howOften: 0.08),
    ]
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }

    /// The colour of the snake, for what is chosen or still there, and its side
    static let snake = Color(hex: 0x3f9e33), snakeSide = Color(hex: 0x24661f)
}

private extension GraphicsContext {
    func block(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ colour: Color) {
        if width > 0, height > 0 { fill(Path(CGRect(x: x, y: y, width: width, height: height)), with: .color(colour)) }
    }
}

/// A sign with a wall around it, built like those of the maze: blocks with a field, posts in the corners, and here and there
/// some grass or snow. Its front and its shadow go on below it, and take no room there.
struct WallPlate: View {
    @Environment(\.zone) private var zone
    @Environment(\.unit) private var unit
    @Environment(\.displayScale) private var scale

    /// How thick the wall is
    static let wall: CGFloat = 13
    /// Around it, for posts, front and shadow
    private static let around: CGFloat = 16

    var body: some View {
        let clay = Clay.all[zone], unit = unit, scale = scale
        Canvas { canvas, size in
            func sharp(_ x: CGFloat) -> CGFloat { (x * scale).rounded() / scale }
            let around = WallPlate.around * unit, front = sharp(8 * unit), joint = sharp(max(1 / scale, 0.9 * unit))
            canvas.translateBy(x: around, y: around)
            let width = size.width - 2 * around, height = size.height - 2 * around
            let columns = max(3, Int((width / (WallPlate.wall * unit)).rounded())), rows = max(3, Int((height / (WallPlate.wall * unit)).rounded()))
            func x(_ i: Int) -> CGFloat { sharp(width * CGFloat(i) / CGFloat(columns)) }
            func y(_ j: Int) -> CGFloat { sharp(height * CGFloat(j) / CGFloat(rows)) }

            canvas.block(4 * unit, 6 * unit, width, height + front, .black.opacity(0.24))
            canvas.block(0, height - 1, width, front + 1, clay.side)
            canvas.block(0, 0, width, height, clay.side)
            // the ground lies lower, and the wall throws a shadow on it
            let left = x(1), top = y(1), right = x(columns - 1), bottom = y(rows - 1)
            canvas.block(left, top, right - left, bottom - top, clay.inside)
            canvas.block(left, top, right - left, sharp(6 * unit), .black.opacity(0.22))
            canvas.block(left, top + sharp(6 * unit), sharp(3 * unit), bottom - top - sharp(6 * unit), .black.opacity(0.22))

            for j in 0..<rows {
                for i in 0..<columns where i == 0 || j == 0 || i == columns - 1 || j == rows - 1 {
                    let isFront = j == rows - 1
                    if isFront && i > 0 { canvas.block(x(i) - joint / 2, height, joint, front, .black.opacity(0.22)) }
                    if (i == 0 || i == columns - 1) && (j == 0 || isFront) { continue }
                    let wide = x(i + 1) - x(i) - joint, high = y(j + 1) - y(j) - joint, x = x(i) + joint / 2, y = y(j) + joint / 2
                    canvas.block(x, y, wide, high, clay.cap)
                    let edge = sharp(2.4 * unit)
                    canvas.block(x + edge, y + edge, wide - 2 * edge, high - 2 * edge, clay.field)
                    guard WallPlate.chance(i, j, columns &* 31 &+ rows) < clay.howOften else { continue }
                    // it grows in the middle of the block, as on the walls
                    canvas.block(x + edge, y + edge, wide - 2 * edge, high - 2 * edge, clay.cover)
                    let spot = sharp(2 * unit)
                    for (across, down) in [(0.30, 0.32), (0.62, 0.26), (0.46, 0.56), (0.70, 0.68), (0.28, 0.72)] {
                        canvas.block(sharp(x + wide * across - spot / 2), sharp(y + high * down - spot / 2), spot, spot, clay.spots)
                    }
                }
            }
            for (i, j) in [(0, 0), (columns - 1, 0), (0, rows - 1), (columns - 1, rows - 1)] {
                let out = sharp(2.5 * unit), wide = x(1) + 2 * out, high = y(1) + 2 * out
                let x = (i == 0 ? 0 : x(i)) - out, y = (j == 0 ? 0 : y(j)) - out, edge = sharp(3.4 * unit)
                canvas.block(x, y + high, wide, j == 0 ? sharp(2.5 * unit) : front - out + sharp(1.5 * unit), clay.side)
                canvas.block(x, y, wide, high, clay.cap)
                canvas.block(x + edge, y + edge, wide - 2 * edge, high - 2 * edge, clay.field)
            }
        }
        .padding(-WallPlate.around * unit)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Always the same for the same block
    private static func chance(_ i: Int, _ j: Int, _ salt: Int) -> Double {
        var hash = UInt32(truncatingIfNeeded: i &* 374_761_393 &+ j &* 668_265_263 &+ salt &* 1_274_126_177)
        hash = (hash ^ hash >> 13) &* 1_274_126_177
        return Double((hash ^ hash >> 16) & 0xffff) / 65536
    }
}

/// One block with something on it, for what one can press
struct Slab: View {
    var colour = Color.snake, side = Color.snakeSide
    @Environment(\.unit) private var unit

    var body: some View {
        colour.overlay(alignment: .bottom) { side.frame(height: 5 * unit).offset(y: 5 * unit) }
            .overlay(alignment: .top) { Color.white.opacity(0.22).frame(height: 2 * unit) }
            .padding(.bottom, 5 * unit)
    }
}

/// The time for this apple: a square of blocks around it that shrink away one after the other
struct BlockClock: View, @MainActor Animatable {
    var time: Double
    let gateIsOpen: Bool
    @Environment(\.unit) private var unit

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    /// As the hand of a clock goes, from the middle at the top
    private static let ring = [(2, 0), (3, 0), (4, 0), (4, 1), (4, 2), (4, 3), (4, 4), (3, 4), (2, 4), (1, 4), (0, 4), (0, 3), (0, 2), (0, 1), (0, 0), (1, 0)]

    var body: some View {
        let shades: (UInt32, UInt32) = gateIsOpen || time > 0.55 ? (0x6fd44a, 0x3f9e33) : time > 0.3 ? (0xffd044, 0xc98f1c) : (0xff5f4c, 0xb62f2a)
        let left = (gateIsOpen ? 1 : time) * Double(Self.ring.count), unit = unit
        Canvas { canvas, size in
            let cell = size.width / 5
            for (i, at) in Self.ring.enumerated() {
                let gap = 0.8 * unit, wide = cell - 2 * gap, x = CGFloat(at.0) * cell + gap, y = CGFloat(at.1) * cell + gap
                canvas.block(x, y, wide, wide, .black.opacity(0.28))
                let rest = min(1, max(0, left - Double(Self.ring.count - 1 - i))), small = wide * rest, inset = (wide - small) / 2
                canvas.block(x + inset, y + inset, small, small, Color(hex: shades.1))
                canvas.block(x + inset, y + inset, small, small * 0.72, Color(hex: shades.0))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The way up, when the gate is open
struct BlockArrow: View {
    @Environment(\.unit) private var unit
    @Environment(\.isStill) private var isStill

    var body: some View {
        let picture = Canvas { canvas, size in
            let cell = size.width / 7
            for (y, row) in ["...#...", "..###..", ".#####.", "#######", "..###..", "..###..", "..###.."].enumerated() {
                for (x, letter) in row.enumerated() where letter == "#" {
                    let isEdge = y == 6 || (y == 3 && !(2...4).contains(x))
                    canvas.block(CGFloat(x) * cell, CGFloat(y) * cell, cell + 0.3, cell + 0.3, .white)
                    if isEdge { canvas.block(CGFloat(x) * cell, CGFloat(y + 1) * cell - cell * 0.4, cell + 0.3, cell * 0.4, Color(hex: 0xb9c4cc)) }
                }
            }
        }
        if isStill {
            picture
        } else {
            picture.phaseAnimator([1.5, -2.5]) { $0.offset(y: $1 * unit) } animation: { _ in .easeInOut(duration: 0.38) }
        }
    }
}

/// The mountain from the side: ten steps in their own colours as far as the snake has come, and dark ones ahead of it
struct BlockMountain: View {
    let maze: Int
    var height: CGFloat = 29
    @Environment(\.unit) private var unit

    var body: some View {
        let unit = unit
        Canvas { canvas, size in
            let wide = size.width / CGFloat(Maze.count), step = (size.height - 9 * unit) / CGFloat(Clay.all.count)
            for i in 1...Maze.count {
                let zone = BlockZone.number(of: i), high = CGFloat(zone + 1) * step, x = CGFloat(i - 1) * wide, y = size.height - high
                if i <= maze {
                    canvas.block(x, y, wide + 0.4, high, Clay.all[zone].cap)
                    canvas.block(x, y, wide + 0.4, 2 * unit, Clay.all[zone].field)
                } else {
                    canvas.block(x, y, wide + 0.4, high, .black.opacity(0.30))
                }
                // where the next part begins
                if i > 1 && zone != BlockZone.number(of: i - 1) { canvas.block(x - 0.5 * unit, y + step, unit, high - step, .black.opacity(0.18)) }
            }
            let y = size.height - CGFloat(BlockZone.number(of: maze) + 1) * step, x = min(max((CGFloat(maze) - 0.5) * wide, 5 * unit), size.width - 5 * unit)
            canvas.block(x - 5 * unit, y - 9 * unit, 10 * unit, 9 * unit, .snake)
            canvas.block(x - 5 * unit, y - 9 * unit, 10 * unit, 6 * unit, Color(hex: 0x74dc4e))
            canvas.block(x + 0.5 * unit, y - 8 * unit, 3.5 * unit, 3.5 * unit, .white)
            canvas.block(x + 2.2 * unit, y - 7.2 * unit, 1.8 * unit, 2 * unit, Color(hex: 0x1c2030))
        }
        .frame(height: height * unit)
        .accessibilityHidden(true)
    }
}

/// A block for each apple that is still to be eaten
struct BlockApples: View {
    let count: Int
    @Environment(\.unit) private var unit

    var body: some View {
        let unit = unit
        Canvas { canvas, size in
            let cell = size.width / 5
            for i in 0..<10 {
                let gap = 0.8 * unit, wide = cell - 2 * gap, x = CGFloat(i % 5) * cell + gap, y = CGFloat(i / 5) * cell + gap
                guard i < count else {
                    canvas.block(x, y, wide, wide, .black.opacity(0.28))
                    continue
                }
                canvas.block(x, y, wide, wide, Color(hex: 0xb02032))
                canvas.block(x, y, wide, wide * 0.72, Color(hex: 0xf0444c))
                canvas.block(x + wide * 0.14, y + wide * 0.12, wide * 0.28, wide * 0.24, Color(hex: 0xff9d98))
            }
        }
        .frame(width: 52 * unit, height: 20.8 * unit)
        .accessibilityHidden(true)
    }
}

/// The head of a snake from the front, with its tongue out: how many lives there are left
struct SnakeHead: View {
    var player = 0
    /// Of the number beside it. The head is larger, but takes no more room than that.
    let size: CGFloat
    @Environment(\.unit) private var unit

    private static let picture = [
        "..llllllll..", ".gggggggggg.", "gwwwggggwwwg", "gwkkggggkkwg", "gwkkggggkkwg", "gwwwggggwwwg", "gggggggggggg",
        "ggggsggsgggg", "gggggggggggg", "dssssssssssd", ".ddddrrdddd.", ".....rr.....", "....r..r....",
    ].map(Array.init)
    /// The top, the face, below the mouth, and the mouth, green and blue
    private static let skins: [[Character: Color]] = [
        ["l": Color(hex: 0x8be85e), "g": Color(hex: 0x57c43c), "d": Color(hex: 0x3a9a2c), "s": Color(hex: 0x24661f)],
        ["l": Color(hex: 0x86aeff), "g": Color(hex: 0x3b82ff), "d": Color(hex: 0x2663d3), "s": Color(hex: 0x1b3c7f)],
    ]
    private static let rest: [Character: Color] = ["w": .white, "k": Color(hex: 0x14202a), "r": Color(hex: 0xf0384a)]

    var body: some View {
        let high = 1.36 * size * unit, cell = high / CGFloat(Self.picture.count), colours = Self.skins[player].merging(Self.rest) { $1 }
        Canvas { canvas, _ in
            for (y, row) in Self.picture.enumerated() {
                for (x, letter) in row.enumerated() {
                    if let colour = colours[letter] { canvas.block(CGFloat(x) * cell, CGFloat(y) * cell, cell + 0.3, cell + 0.3, colour) }
                }
            }
        }
        .frame(width: 12 * cell + 0.3, height: high + 0.3)
        .frame(height: 0.6 * size * unit)
        .accessibilityElement()
        .accessibilityLabel("Lives")
    }
}
