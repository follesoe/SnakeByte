import SnakeByteKit
import SwiftUI

#if !os(visionOS)
/// Where things go on a screen of this size
struct Plan: Equatable {
    /// All of the screen, and what the system wants to have free at its edges
    let size: CGSize, insets: EdgeInsets, unit: CGFloat
    /// How much of the rest is under the keyboard
    let keyboard: CGFloat
    /// In the menu of the title
    let lines: Int
    /// What the camera of the phone covers
    let hidden: [CGRect]
    /// The strip in the middle of a phone that is half open
    let fold: CGRect?
    /// How two are playing, if they are
    let duel: Match.Mode?
    /// The edges of some televisions show nothing, so what has to be read keeps away from them.
    let isTelevision: Bool
    /// Between a menu and the edge of its plate, which is a thick wall
    let margin: CGFloat = 20
    /// Between the signs and the edge of the picture
    let away: CGFloat = 12

    init(_ size: CGSize, _ insets: EdgeInsets, unit: CGFloat, lines: Int, keyboard: CGFloat = 0, hidden: [CGRect] = [], fold: CGRect? = nil, duel: Match.Mode? = nil, isTelevision: Bool = Plan.isTelevision) {
        self.size = size
        self.insets = insets
        self.keyboard = keyboard
        self.unit = unit
        self.lines = lines
        self.hidden = hidden
        self.fold = fold
        self.duel = duel
        self.isTelevision = isTelevision
    }

    #if os(tvOS)
    static let isTelevision = true
    #else
    static let isTelevision = false
    #endif

    // MARK: A phone that is half open

    /// It stands on a table, with one half up and the other one down. Otherwise it is held as a book.
    var isOnTable: Bool { fold.map { $0.width > $0.height } ?? false }

    /// The part with the picture: all of the screen, or the upper or the left half of a phone that is half open. This is where the
    /// system's own views would put it too.
    var stage: CGRect {
        if hasHalves { return halves[0] }
        guard let fold else { return CGRect(origin: .zero, size: size) }
        return CGRect(x: 0, y: 0, width: isOnTable ? size.width : fold.midX, height: isOnTable ? fold.midY : size.height)
    }

    /// The other half, for everything that lies over the picture otherwise
    var board: CGRect? {
        guard fold != nil, !hasHalves else { return nil }
        return isOnTable
            ? CGRect(x: 0, y: stage.maxY, width: size.width, height: size.height - stage.maxY)
            : CGRect(x: stage.maxX, y: 0, width: size.width - stage.maxX, height: size.height)
    }

    /// From the edges of the board to the wall around it. The corners of a screen are round, and the wall is not.
    var boardEdge: EdgeInsets {
        guard let fold else { return EdgeInsets() }
        let round: CGFloat = 16, crease = (isOnTable ? fold.height : fold.width) / 2
        return EdgeInsets(
            top: isOnTable ? crease : max(round, insets.top), leading: isOnTable ? max(round, insets.leading) : crease,
            bottom: max(round, insets.bottom), trailing: max(round, insets.trailing))
    }

    // MARK: Two mazes beside each other

    var hasHalves: Bool { duel?.hasHalves ?? false }

    /// The wall between them, or the fold
    var between: CGRect {
        let thick = 6 * unit
        return areBeside
            ? CGRect(x: (fold?.midX ?? size.width / 2) - thick / 2, y: 0, width: thick, height: size.height)
            : CGRect(x: 0, y: (fold?.midY ?? size.height / 2) - thick / 2, width: size.width, height: thick)
    }

    /// Otherwise one is above the other.
    private var areBeside: Bool { fold.map { $0.width < $0.height } ?? (size.width >= size.height) }

    /// The part of the screen for each of the two players
    var halves: [CGRect] {
        areBeside
            ? [CGRect(x: 0, y: 0, width: between.minX, height: size.height), CGRect(x: between.maxX, y: 0, width: size.width - between.maxX, height: size.height)]
            : [CGRect(x: 0, y: 0, width: size.width, height: between.minY), CGRect(x: 0, y: between.maxY, width: size.width, height: size.height - between.maxY)]
    }

    /// What the system wants to have free at the edges of this half, and what the fold takes
    private func halfInsets(_ i: Int) -> EdgeInsets {
        let crease = fold.map { max(0, (areBeside ? $0.width : $0.height) / 2 - 3 * unit) } ?? 0
        return EdgeInsets(
            top: !areBeside && i == 1 ? crease : insets.top, leading: areBeside && i == 1 ? crease : insets.leading,
            bottom: !areBeside && i == 0 ? crease : insets.bottom, trailing: areBeside && i == 0 ? crease : insets.trailing)
    }

    /// Whether the strips over the halves have less room than this
    func isTight(for width: CGFloat) -> Bool {
        (0..<2).contains { halves[$0].width - halfEdge($0).leading - halfEdge($0).trailing < width * unit }
    }

    /// From the edges of this half to its numbers
    func halfEdge(_ i: Int) -> EdgeInsets {
        let insets = halfInsets(i), least = 11 * unit
        /// Beside the camera there is still some room.
        func side(_ inset: CGFloat) -> CGFloat { max(least, isTelevision ? inset : inset > 40 ? inset - 14 : inset + 4) }
        return EdgeInsets(top: max(least, insets.top + 4), leading: side(insets.leading), bottom: 0, trailing: side(insets.trailing))
    }

    /// Where the maze cannot be in this half
    func covered(half i: Int) -> Cover {
        let half = halves[i], insets = halfInsets(i)
        func side(_ inset: CGFloat) -> Float { Float((inset > 0 ? max(4, inset - 10) : 4) / half.width) }
        return Cover(
            top: Float((halfEdge(i).top + (HalfNumbers.height + 20) * unit) / half.height), bottom: Float((max(insets.bottom, 4) + 5) / half.height),
            left: side(insets.leading), right: side(insets.trailing))
    }

    // MARK: The picture

    /// A phone on its side
    var isLow: Bool { size.height < 480 }
    /// There is little room for the name above the keyboard.
    var hasFlatName: Bool { size.height - insets.top - insets.bottom - keyboard < 240 * unit }

    var aspect: CGFloat { stage.width / max(1, stage.height) }
    /// The numbers stand above the maze and not beside it.
    var isStrip: Bool { fold == nil && aspect < 1.6 }
    var isHigh: Bool { aspect < 1 }

    /// The camera is in a corner, and there is room for signs below it. In the middle of an edge it takes all of that edge.
    var corner: CGRect? {
        hidden.filter { $0.minY <= 1 && ($0.minX <= 1 || $0.maxX >= size.width - 1) }.max { $0.width * $0.height < $1.width * $1.height }
    }

    /// Signs keep away from the edge. Beside the camera of a phone there is still room for them.
    var edge: EdgeInsets {
        if isTelevision { return EdgeInsets() }
        let hasRoom = corner != nil
        func far(_ inset: CGFloat) -> CGFloat {
            if hasRoom && inset > 40 { return away * unit - inset }
            return inset > 40 ? 4 - (inset - 40) : inset > 0 ? 4 : away * unit
        }
        return EdgeInsets(top: max(4, far(insets.top)), leading: far(insets.leading), bottom: far(insets.bottom), trailing: far(insets.trailing))
    }

    /// How much further in the signs at the top begin, where the camera would cover them
    var besideCamera: (leading: CGFloat, trailing: CGFloat) {
        guard let corner else { return (0, 0) }
        return corner.midX < size.width / 2
            ? (max(0, corner.maxX + 4 - insets.leading - edge.leading), 0)
            : (0, max(0, size.width - corner.minX + 4 - insets.trailing - edge.trailing))
    }

    /// How much of the height the menu of the title takes
    private var menu: CGFloat { insets.bottom + edge.bottom + (CGFloat(lines) * MenuView.line + 26 + 2 * margin) * unit }

    /// Where the menu of the title begins, as a part of the height, when it goes from side to side of the picture
    var menuTop: CGFloat? { isHigh && fold == nil ? 1 - menu / size.height : nil }

    /// The name of the game goes above the menu: on the left, or in the middle of a high picture. Where the menu leaves too little
    /// for it, as on a phone on its side, it goes beside it.
    var title: CGRect {
        if fold != nil { return foldedTitle }
        let edge = edge
        // its letters are thick, and lean out a little
        let left = insets.leading + edge.leading + (isHigh ? 0 : besideCamera.leading) + (18 - away) * unit
        // in a high picture it needs all of the width, and goes below the camera
        let top = max(insets.top, isHigh ? corner?.maxY ?? 0 : 0) + 14 * unit
        let high = size.height - menu - top - (isHigh ? 40 : 8) * unit
        let wide = isHigh ? size.width - 2 * left : min(size.width * 0.5, 30.0 / 16 * high)
        if !isHigh, wide < 220 * unit {
            let left = left + (MenuView.width + 2 * margin + 14) * unit
            let wide = min(size.width - insets.trailing - edge.trailing - 18 * unit - left, 0.55 * size.height * 30 / 16)
            return CGRect(x: left / size.width, y: top / size.height, width: wide / size.width, height: 16.0 / 30 * wide / size.height)
        }
        return CGRect(x: left / size.width, y: top / size.height, width: wide / size.width, height: min(high, isHigh ? 0.62 * wide : high) / size.height)
    }

    /// The menu is on the board then, and the name has the picture for itself.
    private var foldedTitle: CGRect {
        let around = 18 * unit, right = isOnTable ? around : boardEdge.leading + 8 * unit
        let wide = isHigh ? stage.width - around - right : stage.width * 0.52
        return CGRect(x: around / stage.width, y: (insets.top + around) / stage.height, width: wide / stage.width, height: 0.62 * wide / stage.height)
    }

    /// One of the two signs beside the maze
    var panel: CGSize {
        let size = isLow ? NumbersView.narrowPanel : NumbersView.panel
        return CGSize(width: size.width * unit, height: size.height * unit)
    }

    /// The part of the picture where the maze cannot be, because the numbers or the fold are there
    var covered: Cover {
        if hasHalves { return covered(half: 0) }
        if let fold {
            let top = Float((insets.top + 8) / stage.height)
            return isOnTable
                ? Cover(top: top, bottom: Float((fold.height / 2 + 6) / stage.height))
                : Cover(top: top, bottom: Float((insets.bottom + 8) / stage.height), sides: Float((fold.width / 2 + 2) / stage.width))
        }
        guard isStrip else {
            let edge = edge, beside = max(insets.leading + edge.leading, insets.trailing + edge.trailing) + panel.width + 4
            return Cover(top: 0.005, bottom: 0.005, signs: SIMD2(Float(beside / size.width), Float((insets.top + edge.top + panel.height + 4) / size.height)))
        }
        let beside = besideCamera, wide = size.width - 2 * away * unit - beside.leading - beside.trailing
        let strip = (duel != nil ? DuelNumbers.strip : wide > NumbersView.rowWidth * unit ? NumbersView.strip : NumbersView.narrowStrip) * unit
        return Cover(top: Float((insets.top + strip + 30 * unit) / size.height), bottom: Float((insets.bottom + 8) / size.height))
    }
}

extension GeometryProxy {
    /// What the hardware covers of this view, and where the phone is folded
    @MainActor var hardware: (hidden: [CGRect], fold: CGRect?) {
        #if os(iOS)
        if #available(iOS 27.1, *) {
            return (reservedRegions(kind: .occlusion).map(\.frame), reservedRegions(kind: .division).first?.frame)
        }
        #endif
        return ([], nil)
    }
}
#endif
