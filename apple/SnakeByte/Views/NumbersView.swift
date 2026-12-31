import SnakeByteArt
import SnakeByteKit
import SwiftUI

/// A number that shines for a moment when it is another one than before
private struct Fresh: ViewModifier {
    let value: Int
    let plain: Color
    @Binding var colour: Color?

    func body(content: Content) -> some View {
        content.onChange(of: value) {
            colour = Ink.fresh
            withAnimation(.easeOut(duration: 0.6)) { colour = nil }
        }
    }
}

private struct Count: View {
    /// Without one, these are the lives, with a head of the snake.
    var title: LocalizedStringResource?
    let value: Int
    var size: CGFloat = 24
    var isLow = false
    @State private var colour: Color?
    @Environment(\.unit) private var unit

    var body: some View {
        let plain = isLow ? Ink.special : Ink.plain
        HStack(alignment: .center, spacing: 0) {
            if let title { Sign(title, size: 14, colour: Ink.plain.opacity(0.8)) } else { SnakeHead(size: size) }
            Spacer(minLength: 5 * unit)
            Sign(verbatim: "\(value)", size: size, colour: colour ?? plain).layoutPriority(1)
        }
        .modifier(Fresh(value: value, plain: plain, colour: $colour))
        .accessibilityElement(children: .combine)
    }
}

/// It counts up to where it is.
private struct Score: View {
    let score: Int
    var isNarrow = false
    @State private var shown = 0.0
    @Environment(\.isStill) private var isStill

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Sign("Score", size: 14, colour: Ink.plain.opacity(0.8))
            Counting(value: isStill ? Double(score) : shown, isNarrow: isNarrow)
                .padding(.top, 8)
        }
        .onChange(of: score, initial: true) {
            withAnimation(score == 0 ? nil : .easeOut(duration: 0.5)) { shown = Double(score) }
        }
        .accessibilityElement()
        .accessibilityLabel(Text("Score \(String(score))"))
    }

    private struct Counting: View, @MainActor Animatable {
        var value: Double
        let isNarrow: Bool

        var animatableData: Double {
            get { value }
            set { value = newValue }
        }

        var body: some View {
            let text = String(Int(value.rounded()))
            // a long one gets smaller letters, as wide as the sign
            let size: CGFloat = isNarrow ? (text.count < 5 ? 25 : text.count < 6 ? 21 : 17) : text.count < 6 ? 28 : 21
            Sign(verbatim: text, size: size).frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

/// The whole maze, small and from above
struct MapView: View {
    let map: Play.Map
    @Environment(\.unit) private var unit

    var body: some View {
        let cell = 5.2 * unit
        Canvas { canvas, _ in
            func squares(_ cells: some Sequence<Cell>, larger: CGFloat = 0) -> Path {
                var path = Path()
                for at in cells where (1...Maze.width).contains(at.x) && (1...Maze.height).contains(at.y) {
                    path.addRect(CGRect(x: CGFloat(at.x - 1) * cell, y: CGFloat(at.y - 1) * cell, width: cell, height: cell).insetBy(dx: -larger, dy: -larger))
                }
                return path
            }
            canvas.fill(squares(Maze.walls(map.maze)), with: .color(Clay.all[BlockZone.number(of: map.maze)].field))
            if map.gateIsOpen { canvas.fill(squares([Maze.exit], larger: 1.2 * unit), with: .color(Ink.fresh)) }
            canvas.fill(squares(map.snake), with: .color(Color(red: 0.36, green: 0.92, blue: 0.24)))
            canvas.fill(squares(map.snake.suffix(1), larger: 0.6 * unit), with: .color(.white))
            canvas.fill(squares(map.apples, larger: 1.2 * unit), with: .color(Color(red: 1, green: 0.24, blue: 0.16)))
        }
        .frame(width: CGFloat(Maze.width) * cell, height: CGFloat(Maze.height) * cell)
        .padding(18 * unit)
        .plate()
        .accessibilityHidden(true)
    }
}

/// How far up the mountain this is
private struct Tower: View {
    let maze: Int
    /// Of the mountain
    var height: CGFloat = 29
    @Environment(\.unit) private var unit

    var body: some View {
        VStack(spacing: 7 * unit) {
            Count(title: "Maze", value: maze, size: 21)
            BlockMountain(maze: maze, height: height)
        }
    }
}

/// How long there is to eat the apple, and how many there are after it
private struct Apples: View {
    let numbers: Play.Numbers
    @State private var colour: Color?
    @State private var jump = false
    @Environment(\.unit) private var unit

    var body: some View {
        let size = 54 * unit
        HStack(alignment: .center, spacing: 0) {
            BlockClock(time: numbers.time, gateIsOpen: numbers.gateIsOpen)
                .animation(.linear(duration: 0.15), value: numbers.time)
                .overlay {
                    if numbers.gateIsOpen {
                        BlockArrow().frame(width: 24 * unit, height: 24 * unit)
                    } else {
                        Fruit().frame(width: 27 * unit, height: 27 * unit).scaleEffect(jump ? 1.3 : 1)
                    }
                }
                .frame(width: size, height: size)
            Spacer(minLength: 8 * unit)
            VStack(alignment: .trailing, spacing: 8 * unit) {
                if numbers.gateIsOpen {
                    Sign("Go up", size: 14, colour: Ink.plain.opacity(0.8))
                    Sign(.open, size: 17)
                } else {
                    HStack(spacing: 8 * unit) {
                        if numbers.extra > 0 { Sign(verbatim: "+\(numbers.extra)", size: 14, colour: Ink.special) }
                        Sign(verbatim: "\(numbers.apples)", size: 28, colour: colour ?? Ink.plain)
                    }
                    BlockApples(count: numbers.apples)
                }
            }
        }
        .onChange(of: numbers.apples + numbers.extra) {
            colour = Ink.fresh
            jump = true
            withAnimation(.easeOut(duration: 0.5)) {
                colour = nil
                jump = false
            }
        }
        .accessibilityElement()
        .accessibilityLabel(numbers.gateIsOpen ? "The gate is open" : "\(numbers.apples + numbers.extra) apples left")
    }
}

/// An apple as a drawing
struct Fruit: View {
    var body: some View {
        Canvas { context, size in
            let s = size.width / 32
            func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hex: UInt32) {
                context.fill(Path(CGRect(x: x * s, y: y * s, width: w * s + 0.3, height: h * s + 0.3)), with: .color(Color(Colour(hex))))
            }
            block(5, 10, 22, 18, 0xe8323c)
            block(8, 7, 16, 24, 0xe8323c)
            block(5, 22, 22, 6, 0xb81f30)
            block(8, 27, 16, 4, 0xb81f30)
            block(8, 11, 5, 5, 0xff8a86)
            block(15, 2, 3, 6, 0x7a4a24)
            block(18, 2, 7, 4, 0x57c43c)
        }
        .accessibilityHidden(true)
    }
}

/// The numbers beside the maze, or in a strip above it where there is no room for that
struct NumbersView: View {
    let numbers: Play.Numbers, best: Int
    let isStrip: Bool
    /// The signs beside the maze on a phone on its side
    var isNarrow = false
    @Environment(\.unit) private var unit

    /// One of the two signs beside the maze. The camera makes room for them.
    static let panel = CGSize(width: 162, height: 184), narrowPanel = CGSize(width: 128, height: 160)
    static let strip: CGFloat = 92, narrowStrip: CGFloat = 176
    /// In a narrower strip the numbers need two rows.
    static let rowWidth: CGFloat = 620
    private var wide: CGFloat { isNarrow ? Self.narrowPanel.width - 2 * Self.edge : 126 }
    /// The wall of a sign is thick.
    private static let edge: CGFloat = 18

    var body: some View {
        if isStrip {
            GeometryReader { room in
                if room.size.width > Self.rowWidth * unit { row } else { twoRows }
            }
        } else {
            // both signs are equally high
            HStack(alignment: .top) {
                // as long as there is no stage, the others share its room
                VStack(alignment: .leading, spacing: (numbers.hasStages ? 9.5 : 17) * unit) {
                    Score(score: numbers.score, isNarrow: isNarrow)
                    Count(value: numbers.lives, size: 21, isLow: numbers.lives <= 1)
                    if numbers.hasStages { Count(title: "Stage", value: numbers.stage, size: 21) }
                    if best > 0 && !isNarrow { Count(title: "Best", value: max(best, numbers.score), size: max(best, numbers.score) < 100_000 ? 15 : 13) }
                }
                .frame(width: wide * unit)
                .frame(maxHeight: .infinity)
                .padding(.vertical, 4 * unit)
                .padding(Self.edge * unit)
                .plate()
                Spacer()
                VStack(alignment: .leading, spacing: 9.5 * unit) {
                    Tower(maze: numbers.maze)
                    apples
                }
                .frame(width: wide * unit)
                .frame(maxHeight: .infinity)
                .padding(.vertical, 4 * unit)
                .padding(Self.edge * unit)
                .plate()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var row: some View {
        HStack(alignment: .center) {
            Score(score: numbers.score).frame(width: wide * unit)
            Spacer()
            VStack(spacing: 10 * unit) {
                Count(value: numbers.lives, size: 19, isLow: numbers.lives <= 1)
                if numbers.hasStages { Count(title: "Stage", value: numbers.stage, size: 19) }
            }
            .frame(width: 100 * unit)
            Spacer()
            Tower(maze: numbers.maze).frame(width: wide * unit)
            Spacer()
            apples.frame(width: wide * unit)
        }
        .padding(Self.edge * unit)
        .plate()
    }

    /// Extra apples and the words at the open gate need more room, and get it from being a little smaller.
    private var apples: some View {
        let size: CGFloat = isNarrow ? 0.84 : 1
        return ViewThatFits(in: .horizontal) {
            Apples(numbers: numbers).environment(\.unit, size * unit)
            Apples(numbers: numbers).environment(\.unit, 0.88 * size * unit)
            Apples(numbers: numbers).environment(\.unit, 0.76 * size * unit)
        }
    }

    private var twoRows: some View {
        VStack(spacing: 14 * unit) {
            HStack(alignment: .center, spacing: 30 * unit) {
                Score(score: numbers.score)
                Apples(numbers: numbers)
            }
            // without a stage the lives are beside the maze, and as large
            HStack(alignment: numbers.hasStages ? .bottom : .top, spacing: 30 * unit) {
                Tower(maze: numbers.maze)
                VStack(spacing: 10 * unit) {
                    Count(value: numbers.lives, size: numbers.hasStages ? 17 : 21, isLow: numbers.lives <= 1)
                    if numbers.hasStages { Count(title: "Stage", value: numbers.stage, size: 17) }
                }
            }
        }
        .padding(Self.edge * unit)
        .plate()
    }
}

/// The same numbers on a board of their own, with a menu in the middle, or the clock and the apples as large as they can be
struct BoardNumbers<Middle: View>: View {
    let numbers: Play.Numbers, best: Int
    /// The columns stand on both sides of the middle, and not above it.
    let isWide: Bool
    @ViewBuilder var middle: Middle
    @Environment(\.unit) private var unit

    var body: some View {
        if isWide {
            HStack(alignment: .top, spacing: 0) {
                left
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
                right
            }
        } else {
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    left
                    Spacer()
                    right
                }
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var hasMiddle: Bool { Middle.self != EmptyView.self }
    private var wide: CGFloat { 128 * unit * 1.15 }

    @ViewBuilder private var content: some View {
        if hasMiddle {
            middle
        } else {
            Apples(numbers: numbers).environment(\.unit, unit * 1.9).frame(width: 128 * unit * 1.9)
        }
    }

    /// Beside the middle there is a lot of room from one number to the next.
    private var apart: CGFloat { (isWide ? 30 : 13) * unit }

    private var left: some View {
        VStack(alignment: .leading, spacing: apart) {
            Score(score: numbers.score)
            Count(value: numbers.lives, size: 21, isLow: numbers.lives <= 1)
            if numbers.hasStages { Count(title: "Stage", value: numbers.stage, size: 21) }
            if best > 0 { Count(title: "Best", value: max(best, numbers.score), size: 21 - CGFloat(max(0, String(max(best, numbers.score)).count - 3)) * 2) }
        }
        .environment(\.unit, unit * 1.15)
        .frame(width: wide)
    }

    private var right: some View {
        VStack(alignment: .leading, spacing: isWide ? apart : 20 * unit) {
            Tower(maze: numbers.maze, height: hasMiddle && !isWide ? 40 : 74)
            if hasMiddle { Apples(numbers: numbers) }
        }
        .environment(\.unit, unit * 1.15)
        .frame(width: wide)
    }
}
