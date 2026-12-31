import SnakeByteArt
import SwiftUI

extension EnvironmentValues {
    /// How large everything is that lies over the picture
    @Entry var unit: CGFloat = 1
    /// For one picture: numbers are there at once and do not count up to where they are.
    @Entry var isStill = false
    /// The part of the way up. The signs are made of what is there.
    @Entry var zone = 0
    /// Signs on a plate need no line around them to be read.
    @Entry var isOnPlate = false
    /// On a phone that is half open all signs are on one board, and need no plates.
    @Entry var isOnBoard = false
}

/// The colours of the signs
enum Ink {
    static let plain = Color.white
    static let fresh = Color(red: 1, green: 0.95, blue: 0.45), special = Color(red: 1, green: 0.85, blue: 0.25), bad = Color(red: 1, green: 0.36, blue: 0.32)
    /// The colours of two players
    static let players = [Color(hex: 0x7be35c), Color(hex: 0x86b4ff)]
}

/// The game's own letters, built of blocks. Where there is less room than they need they get smaller, as some languages have long words.
struct Sign: View {
    let words: Words
    let size: CGFloat
    let colour: Color

    @Environment(\.unit) private var unit
    @Environment(\.isOnPlate) private var isOnPlate
    @Environment(\.displayScale) private var scale
    @Environment(\.language) private var language
    @Environment(\.self) private var surroundings

    init(_ words: Words, size: CGFloat, colour: Color = Ink.plain) {
        self.words = words
        self.size = size
        self.colour = colour
    }

    init(_ words: LocalizedStringResource, size: CGFloat, colour: Color = Ink.plain) { self.init(.said(words), size: size, colour: colour) }

    /// A number or a name
    init(verbatim text: String, size: CGFloat, colour: Color = Ink.plain) { self.init(.asItIs(text), size: size, colour: colour) }

    var body: some View {
        let text = words.text(in: language)
        if Letters.know(text) {
            drawn(text)
        } else {
            Text(text)
                .font(.system(size: size * unit, weight: .semibold, design: .rounded))
                .foregroundStyle(colour)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
        }
    }

    private func drawn(_ text: String) -> some View {
        let clear = Double(colour.resolve(in: surroundings).opacity), dark = Color(red: 0.12, green: 0.12, blue: 0.22)
        return Fitting(columns: Letters.blocks(text).columns, block: max(1, (size * unit / 7 * scale).rounded()) / scale, scale: scale, text: text) {
            ZStack {
                if isOnPlate {
                    Lines(text: text, down: 1).fill(.black.opacity(0.45))
                } else {
                    Lines(text: text, edge: 0.26 * 7).fill(dark)
                    Lines(text: text, down: 0.16 * 7).fill(dark)
                }
                Lines(text: text).fill(clear > 0 ? colour.opacity(1 / clear) : colour)
            }
            .compositingGroup()
            .opacity(clear)
        }
        .accessibilityElement()
        .accessibilityLabel(text)
    }

    #if DEBUG
    /// For tests: how much smaller than they should be some texts are
    static var shrunk: [String: CGFloat] = [:]
    #endif
}

/// As wide as the letters are, or as there is room
private struct Fitting: Layout {
    let columns: Int
    /// How large a block is, and how many pixels make a point
    let block: CGFloat, scale: CGFloat
    let text: String

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard columns > 0 else { return CGSize(width: 0, height: 7 * block) }
        var block = block
        if let room = proposal.width, room < CGFloat(columns) * block - 0.01 {
            // the blocks of a letter are all of the same size on the screen, unless they are very small
            let pixels = room / CGFloat(columns) * scale
            block = max((pixels >= 3 ? pixels.rounded(.down) : pixels) / scale, block * 0.4)
        }
        return CGSize(width: CGFloat(columns) * block, height: 7 * block)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        #if DEBUG
        // the last time counts: before that, everything is tried out with no room at all
        MainActor.assumeIsolated { Sign.shrunk[text] = bounds.height / 7 / block }
        #endif
    }
}

/// The letters as a path, as high as its place
private struct Lines: SwiftUI.Shape {
    let text: String
    /// How far down they are, and how wide the line around them is, in blocks
    var down: CGFloat = 0, edge: CGFloat = 0

    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        let size = rect.height / 7
        for block in Letters.blocks(text).blocks {
            path.addRect(CGRect(x: rect.minX + CGFloat(block.x) * size, y: rect.minY + (CGFloat(block.y) + down) * size, width: size + 0.3, height: size + 0.3))
        }
        return edge > 0 ? path.strokedPath(StrokeStyle(lineWidth: edge * size, lineJoin: .miter)) : path
    }
}

/// A plate behind signs
struct Plate: ViewModifier {
    @Environment(\.isOnBoard) private var isOnBoard

    func body(content: Content) -> some View {
        content
            .environment(\.isOnPlate, true)
            .background { if !isOnBoard { WallPlate() } }
    }
}

/// Between two things on a plate
struct Rule: View {
    @Environment(\.unit) private var unit

    var body: some View { Rectangle().fill(.black.opacity(0.26)).frame(height: 3 * unit) }
}

/// Behind something that one can choose
struct Choosable: View {
    let isChosen: Bool
    /// Whether it can be seen that there is something also when it is not chosen
    var isAlone = false

    var body: some View {
        if isChosen {
            Slab()
        } else if isAlone {
            Slab(colour: .white.opacity(0.13), side: .black.opacity(0.2))
        }
    }
}

extension View {
    func plate() -> some View { modifier(Plate()) }
}
