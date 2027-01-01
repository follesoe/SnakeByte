import SnakeByteArt
import SnakeByteKit
import SwiftUI

/// What the player steers with
enum Hands: String, CaseIterable {
    case controller, keys, finger
    /// The remotes of the Apple TV: with a ring around the pad since 2021, and before that with the pad alone
    case ring, pad
    /// In the air, on Vision Pro
    case hand
}

/// How to play: what it is all about, how to steer, and how to be quick in tight corners. As large as there is room for.
struct HelpView: View {
    let hands: Hands
    /// What it is about on the left, and how to steer on the right. Otherwise one is below the other.
    let isWide: Bool

    /// How large the words may be. On a television they are read from far away, and on a desk they need not fill the window.
    static func sizes(isWide: Bool) -> [CGFloat] {
        #if os(tvOS)
        [16, 14, 13, 12, 11, 10]
        #else
        // the last one is for the lower half of a phone that stands on a table, and its letters are as large as those before it
        (isWide ? [] : [18, 16]) + [14, 13, 12, 11, 10, 9.5]
        #endif
    }

    var body: some View {
        ViewThatFits { ForEach(Self.sizes(isWide: isWide), id: \.self) { HelpPage(hands: hands, isWide: isWide, size: $0) } }
    }
}

struct HelpPage: View {
    let hands: Hands, isWide: Bool
    /// Of the words. All the rest goes by that.
    let size: CGFloat
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit
    @Environment(\.isOnBoard) private var isOnBoard

    /// There is more to say about steering.
    private var wide: CGFloat { 26 * size }
    private var steeringWide: CGFloat { (isWide ? 32 : 26) * size }
    /// The smallest ones are for a phone on its side, where every bit counts.
    private var isTight: Bool { size < 12 }
    private var apart: CGFloat { (isTight ? 0.62 : 0.9) * size * unit }

    var body: some View {
        VStack(spacing: (isTight ? 0.8 : 1.1) * size * unit) {
            Sign("How to play", size: 1.8 * size)
            if isWide {
                HStack(alignment: .top, spacing: 2.4 * size * unit) {
                    VStack(spacing: apart) {
                        MazePicture(size: size)
                        game
                    }
                    steering
                }
            } else {
                VStack(spacing: apart) {
                    game
                    Rule().frame(width: wide * unit)
                    steering
                }
            }
            back
        }
        // the board has a wall of its own, and room beside it
        .padding(.horizontal, isOnBoard ? 0 : 30 * unit)
        .padding(.top, isOnBoard ? 0 : (isTight ? 22 : 26) * unit)
        .padding(.bottom, isOnBoard ? 0 : (isTight ? 20 : 24) * unit)
        .plate()
    }

    private var game: some View {
        VStack(alignment: .leading, spacing: apart) {
            Saying("Climb the mountain, maze by maze.", size: 1.08 * size, wide: wide, colour: Ink.fresh)
            line(.apple, "Eat ten apples. Each one makes you longer.")
            line(.gate, "Then the gate at the top opens. That is the way up.")
            line(.wall, "Do not run into a wall, or into yourself.")
        }
        .frame(width: wide * unit, alignment: .leading)
    }

    private var steering: some View {
        VStack(alignment: .leading, spacing: apart) {
            HandsPicture(hands: hands, size: size).frame(maxWidth: .infinity)
            ForEach(Array(how.enumerated()), id: \.offset) { line($1.0, $1.1, wide: steeringWide) }
            Saying("Quick turns", size: 1.08 * size, wide: steeringWide, colour: Ink.fresh)
            line(quick.0, quick.1, wide: steeringWide)
            line(.early, "You can turn a little early. The snake waits for the opening.", wide: steeringWide)
        }
        .frame(width: steeringWide * unit, alignment: .leading)
    }

    private var how: [(Icon.Kind, LocalizedStringResource)] {
        switch hands {
        case .controller: [(.first, "Steer with the stick or the D-pad."), (.second, "The shoulder buttons turn the snake to its own left or right.")]
        case .keys: [(.first, "Steer with the arrow keys, or with W A S D.")]
        case .finger, .pad: [(.first, "Swipe the way you want to go.")]
        case .ring: [(.first, "Press the ring on the side where you want to go.")]
        case .hand: [(.first, "Pinch, and move your hand the way you want to go.")]
        }
    }

    private var quick: (Icon.Kind, LocalizedStringResource) {
        switch hands {
        case .controller: (.third, "A trigger turns it all the way around. So do two presses on a shoulder button.")
        case .keys: (.around, "Press two keys quickly, one after the other, to turn all the way around.")
        case .ring: (.around, "Press two sides quickly, one after the other, to turn all the way around.")
        case .finger, .pad: (.around, "Keep your finger down, and swipe on for the next turn.")
        case .hand: (.around, "Keep pinching, and move on for the next turn.")
        }
    }

    private func line(_ icon: Icon.Kind, _ text: LocalizedStringResource, wide: CGFloat? = nil) -> some View {
        HStack(spacing: size * unit) {
            Icon(kind: icon).frame(width: 2.6 * size * unit, height: 2.6 * size * unit)
            Saying(text, size: size, wide: (wide ?? self.wide) - 3.6 * size)
        }
    }

    @ViewBuilder private var back: some View {
        let sign = Sign("Back", size: 17).padding(.horizontal, 28 * unit).frame(minHeight: (isTight ? 32 : 38) * unit).background { Slab() }.contentShape(.rect)
        #if os(tvOS)
        sign
        #else
        Button { play.take(.back) } label: { sign }
            .buttonStyle(.plain)
            .focusable(false)
            .hoverEffect(.automatic)
        #endif
    }
}

/// A sentence in the game's own letters, on as many lines as it needs
struct Saying: View {
    let words: Words
    let size: CGFloat, wide: CGFloat
    var colour = Ink.plain
    @Environment(\.unit) private var unit
    @Environment(\.displayScale) private var scale
    @Environment(\.language) private var language

    init(_ words: LocalizedStringResource, size: CGFloat, wide: CGFloat, colour: Color = Ink.plain) {
        self.words = .said(words)
        self.size = size
        self.wide = wide
        self.colour = colour
    }

    var body: some View {
        let text = words.text(in: language), block = max(1, (size * unit / 7 * scale).rounded()) / scale
        VStack(alignment: .leading, spacing: 0.42 * size * unit) {
            ForEach(Array(Self.lines(of: text, columns: Int(wide * unit / block)).enumerated()), id: \.offset) { Sign(verbatim: $1, size: size, colour: colour) }
        }
        .frame(width: wide * unit, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel(text)
    }

    /// As few lines as possible, and all of them about as long
    static func lines(of text: String, columns: Int) -> [String] {
        let words = text.split(separator: " ").map { (text: String($0), wide: Letters.advance(String($0))) }, space = Letters.advance(" ")
        /// How many words are on each line, and how wide the widest one is
        func broken(at columns: Int) -> (counts: [Int], widest: Int) {
            var counts: [Int] = [], wide = 0, widest = 0
            for word in words {
                if !counts.isEmpty, wide + space + word.wide - 1 <= columns {
                    counts[counts.count - 1] += 1
                    wide += space + word.wide
                } else {
                    counts.append(1)
                    wide = word.wide
                }
                widest = max(widest, wide - 1)
            }
            return (counts, widest)
        }
        var best = broken(at: columns), narrow = best.widest - 1
        while narrow > 0 {
            let next = broken(at: narrow)
            guard next.counts.count == best.counts.count, next.widest < best.widest else { break }
            best = next
            narrow = next.widest - 1
        }
        var rest = words[...]
        return best.counts.map { count in
            defer { rest = rest.dropFirst(count) }
            return rest.prefix(count).map(\.text).joined(separator: " ")
        }
    }
}

private extension GraphicsContext {
    /// So many cells from the left and from the top, in a picture made of cells
    func cells(_ x: Double, _ y: Double, _ wide: Double, _ high: Double, _ size: CGFloat, _ colour: Color) {
        fill(Path(CGRect(x: x * size, y: y * size, width: wide * size + 0.3, height: high * size + 0.3)), with: .color(colour))
    }
}

/// The colours of what one can press, in the picture and before the words about it
private enum Shade {
    static let first = (Color(hex: 0x6fd44a), Color(hex: 0x3f9e33)), second = (Color(hex: 0xffd044), Color(hex: 0xc98f1c)), third = (Color(hex: 0xff7a4c), Color(hex: 0xb9421f))
    static let dark = Color(hex: 0x2a2f3c), light = Color(hex: 0x4a5164), dim = Color(hex: 0x6d7488), edge = Color(hex: 0x171a22)
}

/// A small picture before a sentence
private struct Icon: View {
    enum Kind {
        case apple, gate, wall, around, early
        /// The colour of a part of the picture above
        case first, second, third
    }

    let kind: Kind

    private static let pictures: [Kind: [String]] = [
        .apple: [
            "......ll....", ".....bll....", ".....b......", "..rrrbrrrr..", ".rhhrrrrrrr.", ".rhhrrrrrrr.", ".rrrrrrrrrr.", ".rrrrrrrrrr.", ".ddrrrrrrdd.", "..dddddddd..", "...dd..dd...", "............",
        ],
        .gate: [
            "gggggggggggg", "gGGGGGGGGGGg", "gG...ww...Gg", "gG..wwww..Gg", "gG.wwwwww.Gg", "gG...ww...Gg", "gG...ww...Gg", "gG...ww...Gg", "gG...ww...Gg", "gG........Gg", "gG........Gg", "............",
        ],
        .wall: [
            "x..........x", "xx........xx", ".xxbbbbbbxx.", "..xxbbbbxx..", "..bxxbbxxb..", "..BBxxxxBB..", "..bbbxxbbb..", "..bbxxxxbb..", "..Bxx..xxB..", "..xx....xx..", ".xx......xx.", "xx........xx",
        ],
        .around: [
            "............", "..wwwwwww...", ".wwwwwwwww..", ".ww.....ww..", ".ww.....ww..", ".ww.....ww..", ".ww...wwwwww", ".ww....wwww.", ".ww.....ww..", ".ww.........", ".ww.........", "............",
        ],
        .early: [
            "............", ".......w....", ".......ww...", "..wwwwwwww..", "..wwwwwwwww.", "..wwwwwwww..", "..ww...ww...", "..ww...w....", "............", "..ww........", "............", "..ww........",
        ],
    ]
    private static let colours: [Character: Color] = [
        "l": Color(hex: 0x6fd44a), "b": Color(hex: 0x9d6b3c), "B": Color(hex: 0x7a4e28), "r": Color(hex: 0xf0444c), "h": Color(hex: 0xff9d98), "d": Color(hex: 0xb02032),
        "g": Color(hex: 0x6fd44a), "G": Color(hex: 0x3f9e33), "w": .white, "x": Color(hex: 0xff5f4c),
    ]

    var body: some View {
        Canvas { canvas, size in
            let cell = min(size.width, size.height) / 12
            guard let picture = Self.pictures[kind] else {
                let shade = kind == .first ? Shade.first : kind == .second ? Shade.second : Shade.third
                canvas.cells(2.5, 3, 7, 7, cell, shade.1)
                canvas.cells(2.5, 3, 7, 5.2, cell, shade.0)
                return
            }
            for (y, row) in picture.enumerated() {
                for (x, letter) in row.enumerated() {
                    if let colour = Self.colours[letter] { canvas.cells(Double(x), Double(y), 1, 1, cell, colour) }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

private extension Direction {
    /// An arrow of five cells, away from the middle at `x` and `y`
    func arrow(_ canvas: GraphicsContext, _ x: Double, _ y: Double, _ cell: CGFloat, _ colour: Color) {
        for (row, wide) in [1.0, 3, 5].enumerated() {
            let far = Double(row) - 1.5
            switch self {
            case .up: canvas.cells(x - wide / 2, y + far, wide, 1, cell, colour)
            case .down: canvas.cells(x - wide / 2, y - far - 1, wide, 1, cell, colour)
            case .left: canvas.cells(x + far, y - wide / 2, 1, wide, cell, colour)
            case .right: canvas.cells(x - far - 1, y - wide / 2, 1, wide, cell, colour)
            }
        }
    }
}

/// A picture made of cells, for words of a size
private struct Cells: View {
    let size: CGFloat, wide: CGFloat, high: CGFloat
    let paint: (GraphicsContext, CGFloat) -> Void
    @Environment(\.unit) private var unit
    @Environment(\.displayScale) private var scale

    var body: some View {
        let cell = max(1, (size / 3 * unit * scale).rounded()) / scale
        Canvas { canvas, _ in paint(canvas, cell) }.frame(width: wide * cell, height: high * cell).accessibilityHidden(true)
    }
}

/// A small maze from above: the snake, some apples, and the gate that is open
private struct MazePicture: View {
    let size: CGFloat

    var body: some View {
        Cells(size: size, wide: 42, high: 21) { canvas, cell in
            canvas.cells(0, 0, 42, 21, cell, Color(hex: 0xa9d56a))
            for y in 0..<6 {
                for x in 0..<14 where (x + y).isMultiple(of: 2) { canvas.cells(Double(x) * 3, Double(y) * 3 + 2, 3, 3, cell, Color(hex: 0x9ccb5c)) }
            }
            // the walls, with the gate in the middle of the upper one
            for (x, y, wide, high) in [(0.0, 0.0, 2.0, 21.0), (40, 0, 2, 21), (0, 19, 42, 2), (0, 0, 18, 2.4), (24, 0, 18, 2.4), (8, 7, 8, 2), (26, 7, 8, 2), (26, 13, 8, 2)] {
                canvas.cells(x, y, wide, high, cell, Color(hex: 0x8a5a30))
                canvas.cells(x, y, wide, high - 0.7, cell, Color(hex: 0xc08a55))
            }
            for x in [16.8, 23.8] { canvas.cells(x, 0, 1.4, 3, cell, Color(hex: 0x3f9e33)) }
            Direction.up.arrow(canvas, 21, 3.1, cell, .white)
            // the snake is on its way there
            for (i, at) in [(6.0, 15.0), (8, 15), (10, 15), (12, 15), (14, 15), (16, 15), (18, 15), (20, 15), (20, 13), (20, 11)].enumerated() {
                canvas.cells(at.0, at.1, 2, 2, cell, Color(hex: i.isMultiple(of: 2) ? 0x3b9a2f : 0x2c7f25))
            }
            canvas.cells(19.6, 8.6, 2.8, 2.6, cell, Color(hex: 0x3b9a2f))
            for x in [19.8, 21.4] {
                canvas.cells(x, 9, 0.9, 1, cell, .white)
                canvas.cells(x + 0.2, 9, 0.5, 0.5, cell, Color(hex: 0x14202a))
            }
            for (x, y) in [(5.0, 10.5), (29, 10), (36, 16), (36, 4)] {
                canvas.cells(x, y, 2, 2, cell, Color(hex: 0xd5303c))
                canvas.cells(x, y, 2, 1.4, cell, Color(hex: 0xf0444c))
                canvas.cells(x + 0.8, y - 0.6, 0.7, 0.6, cell, Color(hex: 0x2c7f25))
            }
        }
    }
}

/// What the player holds, with the parts that steer in the colours of the words below
private struct HandsPicture: View {
    let hands: Hands, size: CGFloat

    var body: some View {
        let cells = Self.size(hands)
        Cells(size: size, wide: cells.width, high: cells.height) { canvas, cell in
            switch hands {
            case .controller: Self.controller(canvas, cell)
            case .keys: Self.keys(canvas, cell)
            case .finger: Self.finger(canvas, cell)
            case .ring, .pad: Self.remote(canvas, cell, hasRing: hands == .ring)
            case .hand: Self.hand(canvas, cell)
            }
        }
    }

    private static func size(_ hands: Hands) -> CGSize {
        switch hands {
        case .controller: CGSize(width: 34, height: 22)
        case .keys: CGSize(width: 48, height: 15)
        case .finger: CGSize(width: 34, height: 19)
        case .ring, .pad: CGSize(width: 21, height: 22)
        case .hand: CGSize(width: 34, height: 19)
        }
    }

    private static func controller(_ canvas: GraphicsContext, _ cell: CGFloat) {
        for x in [4.0, 24] {
            canvas.cells(x, 0, 6, 4, cell, Shade.third.1)
            canvas.cells(x, 0, 6, 2.4, cell, Shade.third.0)
        }
        for x in [3.0, 22] {
            canvas.cells(x, 3.4, 9, 3, cell, Shade.second.1)
            canvas.cells(x, 3.4, 9, 1.8, cell, Shade.second.0)
        }
        canvas.cells(12, 4.4, 10, 2, cell, Shade.dim)
        // the body, and what one holds it by
        canvas.cells(2, 6, 30, 10, cell, Shade.dark)
        canvas.cells(1, 8, 32, 7, cell, Shade.dark)
        for x in [0.0, 25] {
            canvas.cells(x, 12, 9, 7, cell, Shade.dark)
            canvas.cells(x + 1, 19, 6, 2, cell, Shade.dark)
            canvas.cells(x + 1, 21, 6, 0.8, cell, Shade.edge)
        }
        canvas.cells(3, 6, 28, 1, cell, Shade.light)
        // the left stick and the pad
        canvas.cells(4.5, 7.8, 6, 6, cell, Shade.edge)
        canvas.cells(5.5, 8.8, 4, 4, cell, Shade.first.1)
        canvas.cells(5.5, 8.8, 4, 2.8, cell, Shade.first.0)
        canvas.cells(12, 11.5, 2, 6, cell, Shade.first.0)
        canvas.cells(10, 13.5, 6, 2, cell, Shade.first.0)
        // what does not steer
        canvas.cells(18.5, 11.5, 5, 5, cell, Shade.edge)
        canvas.cells(19.5, 12.5, 3, 3, cell, Shade.light)
        for (x, y) in [(26.0, 7.8), (23.8, 9.9), (28.2, 9.9), (26, 12)] { canvas.cells(x, y, 2, 2, cell, Shade.dim) }
        for x in [14.5, 18] { canvas.cells(x, 8.6, 1.6, 1, cell, Shade.dim) }
    }

    private static func key(_ canvas: GraphicsContext, _ x: Double, _ y: Double, _ cell: CGFloat) {
        canvas.cells(x, y, 6.6, 6.6, cell, Shade.first.1)
        canvas.cells(x, y, 6.6, 5.6, cell, Shade.first.0)
    }

    private static func keys(_ canvas: GraphicsContext, _ cell: CGFloat) {
        for (way, x, y) in [(Direction.up, 7.2, 0.0), (.left, 0, 7.4), (.down, 7.2, 7.4), (.right, 14.4, 7.4)] {
            key(canvas, x, y, cell)
            way.arrow(canvas, x + 3.3, y + 2.8, cell, .white)
        }
        for (letter, x, y) in [("W", 33.7, 0.0), ("A", 26.5, 7.4), ("S", 33.7, 7.4), ("D", 40.9, 7.4)] {
            key(canvas, x, y, cell)
            let shape = Letters.blocks(letter), small = 0.58
            for block in shape.blocks { canvas.cells(x + 3.3 + (Double(block.x) - Double(shape.columns) / 2) * small, y + 0.8 + Double(block.y) * small, small, small, cell, .white) }
        }
    }

    /// The way of something that moves, around a corner and on
    private static func way(_ canvas: GraphicsContext, _ cell: CGFloat) {
        for x in stride(from: 9.0, through: 19, by: 2) { canvas.cells(x, 12.5, 1.2, 1.2, cell, Shade.first.0) }
        for y in stride(from: 10.5, through: 7, by: -2) { canvas.cells(19, y, 1.2, 1.2, cell, Shade.first.0) }
        Direction.up.arrow(canvas, 19.6, 5, cell, Shade.first.0)
    }

    private static func finger(_ canvas: GraphicsContext, _ cell: CGFloat) {
        canvas.cells(0, 1, 34, 17, cell, Shade.edge)
        canvas.cells(1, 0, 32, 19, cell, Shade.edge)
        canvas.cells(2, 1.5, 30, 16, cell, Shade.light)
        way(canvas, cell)
        tip(canvas, cell)
    }

    /// Where the finger came down
    private static func tip(_ canvas: GraphicsContext, _ cell: CGFloat) {
        canvas.cells(4.6, 10.6, 5, 5, cell, .white.opacity(0.35))
        canvas.cells(5.6, 11.6, 3, 3, cell, .white)
    }

    private static func hand(_ canvas: GraphicsContext, _ cell: CGFloat) {
        way(canvas, cell)
        tip(canvas, cell)
    }

    private static func remote(_ canvas: GraphicsContext, _ cell: CGFloat, hasRing: Bool) {
        let middle = 10.5
        canvas.cells(1, 0, 19, 22, cell, Color(hex: 0xb9c0cc))
        canvas.cells(1, 21, 19, 1, cell, Color(hex: 0x8d95a5))
        for y in 0..<17 {
            for x in 0..<17 {
                let far = ((Double(x) - 8) * (Double(x) - 8) + (Double(y) - 8) * (Double(y) - 8)).squareRoot()
                guard far < 8.5 else { continue }
                let isRing = far > 4.6
                canvas.cells(Double(x) + 2, Double(y) + 2, 1, 1, cell, hasRing ? isRing ? Shade.first.0 : Shade.dark : Shade.dark)
            }
        }
        if hasRing {
            for (x, y) in [(middle, 4.0), (middle, 17), (4, middle), (17, middle)] { canvas.cells(x - 0.6, y - 0.6, 1.2, 1.2, cell, .white) }
        } else {
            for (way, x, y) in [(Direction.up, middle, 5.5), (.down, middle, 15.5), (.left, 5.5, middle), (.right, 15.5, middle)] { way.arrow(canvas, x, y, cell, Shade.first.0) }
            canvas.cells(middle - 1, middle - 1, 2, 2, cell, .white)
        }
    }
}
