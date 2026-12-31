import SnakeByteArt
import SnakeByteKit
import SwiftUI

#if !os(visionOS)
/// A block for each maze that one has to win
private struct WonBlocks: View {
    let count: Int
    @Environment(\.unit) private var unit

    var body: some View {
        HStack(spacing: 3 * unit) {
            ForEach(0..<Duel.winsNeeded, id: \.self) { i in
                Rectangle()
                    .fill(i < count ? Color(hex: 0xffd044) : .black.opacity(0.28))
                    .overlay(alignment: .bottom) { if i < count { Color(hex: 0xc98f1c).frame(height: 4 * unit) } }
                    .frame(width: 14 * unit, height: 14 * unit)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(count) won")
    }
}

/// A number with a look of its own when it has just changed
private struct Lively: View {
    let value: Int, size: CGFloat
    @State private var colour: Color?

    var body: some View {
        Sign(verbatim: "\(value)", size: size, colour: colour ?? Ink.plain)
            .onChange(of: value) {
                colour = Ink.fresh
                withAnimation(.easeOut(duration: 0.6)) { colour = nil }
            }
    }
}

/// The time for an apple around it, or the way up
private struct Clock: View {
    let time: Double, gateIsOpen: Bool, size: CGFloat
    @Environment(\.unit) private var unit

    var body: some View {
        BlockClock(time: time, gateIsOpen: gateIsOpen)
            .animation(.linear(duration: 0.15), value: time)
            .overlay {
                if gateIsOpen { BlockArrow().padding(size * 0.28 * unit) } else { Fruit().padding(size * 0.25 * unit) }
            }
            .frame(width: size * unit, height: size * unit)
    }
}

/// When both are in the same maze: how many of the ten apples each of them has. In the corners at the top, or in a strip above the
/// maze where there is no room for that
struct DuelNumbers: View {
    let sides: [Race.Side]
    let isStrip: Bool
    /// On a phone on its side
    var isNarrow = false
    @Environment(\.unit) private var unit

    /// How high it is
    static let strip: CGFloat = 82

    var body: some View {
        if isStrip {
            HStack(spacing: 5 * unit) {
                name(0, .leading)
                Fruit().frame(width: 19 * unit, height: 19 * unit).padding(.leading, 2 * unit)
                Lively(value: sides[0].eaten, size: 28)
                Spacer(minLength: 0)
                VStack(spacing: 7 * unit) {
                    Sign(.left, size: 12, colour: Ink.plain.opacity(0.8))
                    Lively(value: sides[0].left, size: 19)
                }
                Spacer(minLength: 0)
                Lively(value: sides[1].eaten, size: 28)
                Fruit().frame(width: 19 * unit, height: 19 * unit).padding(.trailing, 2 * unit)
                name(1, .trailing)
            }
            .frame(height: (Self.strip - 36) * unit)
            .padding(18 * unit)
            .plate()
        } else {
            HStack(alignment: .top) {
                DuelPanel(player: 0, side: sides[0]).padding(18 * unit).plate()
                Spacer()
                DuelPanel(player: 1, side: sides[1]).padding(18 * unit).plate()
            }
            .environment(\.duelWidth, (isNarrow ? NumbersView.narrowPanel.width : NumbersView.panel.width) - 36)
        }
    }

    private func name(_ player: Int, _ alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 9 * unit) {
            Sign(Match.colours[player], size: 16, colour: Ink.players[player])
            WonBlocks(count: sides[player].won)
        }
    }
}

extension EnvironmentValues {
    @Entry var duelWidth: CGFloat = 126
}

/// One player's numbers in the same maze
struct DuelPanel: View {
    let player: Int, side: Race.Side
    @Environment(\.unit) private var unit
    @Environment(\.duelWidth) private var width

    var body: some View {
        VStack(alignment: .leading, spacing: 12 * unit) {
            Sign(Match.colours[player], size: 20, colour: Ink.players[player])
            HStack {
                Fruit().frame(width: 30 * unit, height: 30 * unit)
                Spacer(minLength: 0)
                Lively(value: side.eaten, size: 34)
            }
            HStack(spacing: 0) {
                Sign(.left, size: 14, colour: Ink.plain.opacity(0.8))
                Spacer(minLength: 5 * unit)
                Lively(value: side.left, size: 17)
            }
            HStack(spacing: 0) {
                Sign("Won", size: 14, colour: Ink.plain.opacity(0.8))
                Spacer(minLength: 5 * unit)
                WonBlocks(count: side.won)
            }
        }
        .frame(width: width * unit)
        .padding(.vertical, 2 * unit)
        .accessibilityElement(children: .combine)
    }
}

/// When each has a maze: a strip above it
struct HalfNumbers: View {
    let player: Int, side: Race.Side
    var hasPause = false
    /// On the smallest phones there is no room for the word beside the button.
    var isTight = false
    @Environment(\.unit) private var unit

    static let height: CGFloat = 80
    /// With all its words
    static let width: CGFloat = 360

    var body: some View {
        HStack(spacing: 12 * unit) {
            VStack(alignment: .leading, spacing: 9 * unit) {
                Sign(Match.colours[player], size: 18, colour: Ink.players[player])
                HStack(spacing: 7 * unit) {
                    if !isTight { Sign("Won", size: 12, colour: Ink.plain.opacity(0.8)) }
                    WonBlocks(count: side.won)
                }
            }
            Spacer(minLength: 0)
            Clock(time: side.time, gateIsOpen: side.gateIsOpen, size: 46)
            Group {
                if side.gateIsOpen {
                    Sign("Go up", size: 14)
                } else {
                    HStack(spacing: 7 * unit) {
                        if side.extra > 0 { Sign(verbatim: "+\(side.extra)", size: 14, colour: Ink.special) }
                        Lively(value: side.left, size: 30)
                    }
                }
            }
            .frame(minWidth: 50 * unit, alignment: .trailing)
            #if os(iOS)
            if hasPause { PauseButton().environment(\.unit, unit * 0.86) }
            #endif
        }
        .frame(height: (Self.height - 32) * unit)
        .padding(.vertical, 16 * unit)
        .padding(.horizontal, 20 * unit)
        .plate()
    }
}

/// When each of them climbs for points: all that one player has beside the maze, in a strip above it
struct ClimberNumbers: View {
    let player: Int, numbers: Play.Numbers
    var hasPause = false
    /// On the smallest phones all of it is smaller.
    var isTight = false
    @Environment(\.unit) private var unit

    /// At full size, with the button
    static let width: CGFloat = 400

    var body: some View {
        let score = String(numbers.score)
        let sizes: [CGFloat] = isTight ? [22, 18, 15] : [24, 21, 18]
        // as far apart as there is room, and on a phone close enough for the button
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 9 * unit) {
                Sign(Match.colours[player], size: isTight ? 13 : 15, colour: Ink.players[player])
                Lively(value: numbers.score, size: sizes[min(max(score.count - 4, 0), 2)])
            }
            // the rest does not move while the score gets longer
            .frame(width: (isTight ? 82 : 96) * unit, alignment: .leading)
            Spacer(minLength: (isTight ? 6 : 12) * unit)
            VStack(spacing: 10 * unit) {
                count(nil, numbers.lives, isLow: numbers.lives <= 1)
                count("Maze", numbers.maze)
            }
            .frame(width: (isTight ? 66 : 82) * unit)
            Spacer(minLength: (isTight ? 6 : 12) * unit)
            HStack(spacing: 7 * unit) {
                Clock(time: numbers.time, gateIsOpen: numbers.gateIsOpen, size: isTight ? 40 : 46)
                Group {
                    if numbers.gateIsOpen {
                        Sign("Go up", size: isTight ? 9 : 11)
                    } else {
                        VStack(alignment: .trailing, spacing: 5 * unit) {
                            Lively(value: numbers.apples, size: numbers.extra > 0 ? 20 : 26)
                            if numbers.extra > 0 { Sign(verbatim: "+\(numbers.extra)", size: 13, colour: Ink.special) }
                        }
                    }
                }
                .frame(width: (isTight ? 38 : 46) * unit, alignment: .trailing)
            }
            #if os(iOS)
            if hasPause { PauseButton().environment(\.unit, unit * (isTight ? 0.76 : 0.86)).padding(.leading, (isTight ? 9 : 14) * unit) }
            #endif
        }
        .frame(height: (HalfNumbers.height - 32) * unit)
        .padding(.vertical, 16 * unit)
        .padding(.horizontal, 20 * unit)
        .plate()
    }

    /// Without a title, these are the lives, with a head of the snake.
    private func count(_ title: LocalizedStringResource?, _ value: Int, isLow: Bool = false) -> some View {
        let size: CGFloat = isTight ? 15 : 17
        return HStack(spacing: 0) {
            if let title { Sign(title, size: isTight ? 9 : 11, colour: Ink.plain.opacity(0.8)) } else { SnakeHead(player: player, size: size) }
            Spacer(minLength: 4 * unit)
            Sign(verbatim: "\(value)", size: size, colour: isLow ? Ink.special : Ink.plain).layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The signs over the two mazes beside each other, and the wall between them
struct HalvesView: View {
    let plan: Plan
    @Environment(Play.self) private var play

    var body: some View {
        let unit = plan.unit
        ZStack(alignment: .topLeading) {
            Clay.all[play.zone].side
                .frame(width: plan.between.width, height: plan.between.height)
                .offset(x: plan.between.minX, y: plan.between.minY)
            if let match = play.match, play.page != .loading {
                ForEach(0..<2, id: \.self) { player in
                    let half = plan.halves[player]
                    ZStack(alignment: .top) {
                        numbers(of: player, in: match).padding(plan.halfEdge(player))
                        if play.page == .duel, let banner = match.banner(for: player) {
                            BannerView(banner: banner)
                                .id(banner.id)
                                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                                .padding(.top, HalfNumbers.height * unit)
                                .frame(maxHeight: .infinity)
                                .allowsHitTesting(false)
                        }
                    }
                    .animation(.easeOut(duration: 0.2), value: match.banner(for: player))
                    .frame(width: half.width, height: half.height, alignment: .top)
                    .overlay { Curtain(isDark: match.isDark(player)) }
                    .clipped()
                    .offset(x: half.minX, y: half.minY)
                    // each has a world of its own
                    .environment(\.zone, BlockZone.number(of: match.maze(of: player)))
                }
            }
            // on a phone that is half open nothing lies over the fold
            let isNaming = play.page == .name, menu = plan.fold == nil ? CGRect(origin: .zero, size: plan.size) : plan.halves[isNaming && plan.isOnTable ? 0 : 1]
            Group {
                switch play.page {
                case .paused: PausedView(isLow: plan.isLow)
                case .won: if let match = play.match { WonView(match: match, isLow: plan.isLow) }
                case .name: NameView(isFlat: plan.hasFlatName).id(play.writer).padding(.bottom, plan.isOnTable ? 0 : plan.keyboard)
                case .scores: ScoresView(scores: play.highScores, mine: play.mine, choices: play.choices, chosen: play.choice, isFlat: menu.height < 480)
                default: EmptyView()
                }
            }
            .frame(width: menu.width, height: menu.height)
            .offset(x: menu.minX, y: menu.minY)
            Curtain()
        }
        .animation(.easeOut(duration: 0.2), value: play.page)
        .environment(\.unit, unit)
        .environment(\.zone, play.zone)
    }

    @ViewBuilder private func numbers(of player: Int, in match: Match) -> some View {
        let hasPause = player == 1 && play.page == .duel
        if let race = match as? Race { HalfNumbers(player: player, side: race.sides[player], hasPause: hasPause, isTight: plan.isTight(for: HalfNumbers.width)) }
        if let climbers = match as? Climbers { ClimberNumbers(player: player, numbers: climbers.numbers[player], hasPause: hasPause, isTight: plan.isTight(for: ClimberNumbers.width)) }
    }
}

/// How do you want to play? And who steers with what
struct TwoView: View {
    /// On a phone that lies on its side
    let isFlat: Bool
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit

    var body: some View {
        VStack(spacing: (isFlat ? 11 : 18) * unit) {
            Sign("Two players", size: isFlat ? 20 : 26)
            VStack(spacing: 9 * unit) {
                ForEach(0..<2, id: \.self) { player in
                    let words = play.seats.words(player)
                    HStack {
                        Sign(Match.colours[player], size: 15, colour: Ink.players[player])
                        Spacer(minLength: 0)
                        Sign(words ?? .asItIs("-"), size: 13, colour: Ink.plain.opacity(words == nil ? 0.5 : 1))
                    }
                }
            }
            .padding(.horizontal, 16 * unit)
            .frame(width: 330 * unit)
            Rule().frame(width: 330 * unit)
            MenuView(choices: play.choices, chosen: play.choice, isFlat: isFlat)
            VStack(spacing: 7 * unit) {
                ForEach(Array(words.enumerated()), id: \.offset) { Sign($1, size: 11, colour: play.seats.isReady ? Ink.plain.opacity(0.85) : Ink.special) }
            }
            .frame(height: 29 * unit)
        }
        .frame(width: MenuView.width * unit)
        .padding((isFlat ? 22 : 24) * unit)
        .plate()
    }

    /// Two lines about what is chosen
    private var words: [LocalizedStringResource] {
        guard play.seats.isReady else { return ["You need one more controller."] }
        let choices = play.choices
        return switch choices.indices.contains(play.choice) ? choices[play.choice].kind : .back {
        case .duel(.together): ["A race for the same ten apples.", "A crash costs you one of yours."]
        case .duel(.apart): ["The same maze for each of you.", "First one out at the top wins it."]
        case .duel(.score): ["A whole game for each of you.", "It ends when both are out of lives."]
        case .world: ["Where a race begins.", "High score begins in maze 1."]
        default: ["In the first two, whoever wins", "three mazes first wins the game."]
        }
    }
}

struct PausedView: View {
    let isLow: Bool
    var title: LocalizedStringResource = "Paused"
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit

    var body: some View {
        VStack(spacing: (isLow ? 14 : 26) * unit) {
            Sign(title, size: isLow ? 26 : 36)
            if play.match != nil && !play.seats.isReady { Sign("You need one more controller.", size: 12, colour: Ink.special) }
            MenuView(choices: play.choices, chosen: play.choice)
        }
        .frame(width: MenuView.width * unit)
        .padding(24 * unit)
        .plate()
    }
}

/// Who has won
struct WonView: View {
    let match: Match, isLow: Bool
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit

    var body: some View {
        VStack(spacing: (isLow ? 16 : 24) * unit) {
            if let winner = match.winner {
                Sign(winner == 0 ? "Green wins!" : "Blue wins!", size: isLow ? 28 : 36, colour: Ink.players[winner])
            } else {
                Sign("A tie!", size: isLow ? 28 : 36, colour: Ink.special)
            }
            if let race = match as? Race { mazes(race) }
            if let climbers = match as? Climbers { points(climbers) }
            MenuView(choices: play.choices, chosen: play.choice)
        }
        .frame(width: MenuView.width * unit)
        .padding(24 * unit)
        .plate()
    }

    private func mazes(_ race: Race) -> some View {
        HStack(spacing: 18 * unit) {
            Sign(verbatim: "\(race.sides[0].won)", size: isLow ? 40 : 54, colour: Ink.players[0])
            Sign(verbatim: ":", size: isLow ? 30 : 40)
            Sign(verbatim: "\(race.sides[1].won)", size: isLow ? 40 : 54, colour: Ink.players[1])
        }
        .padding(.vertical, 4 * unit)
    }

    /// The scores, how far each of them has come, and who is on the list now
    private func points(_ climbers: Climbers) -> some View {
        VStack(spacing: (isLow ? 14 : 20) * unit) {
            ForEach(0..<2, id: \.self) { player in
                let numbers = climbers.numbers[player], rank = play.entries[player].flatMap(play.highScores.rank)
                HStack(alignment: .center, spacing: 0) {
                    VStack(alignment: .leading, spacing: 8 * unit) {
                        Sign(Match.colours[player], size: 17, colour: Ink.players[player])
                        Sign(rank.map { "Number \($0) on the list!" } ?? "Maze \(numbers.maze)", size: 11, colour: rank == nil ? Ink.plain.opacity(0.8) : Ink.special)
                    }
                    Spacer(minLength: 0)
                    Sign(verbatim: "\(numbers.score)", size: numbers.score < 100_000 ? 30 : 24, colour: player == climbers.winner ? Ink.players[player] : Ink.plain).layoutPriority(1)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16 * unit)
        .frame(width: 330 * unit)
        .padding(.vertical, 4 * unit)
    }
}
#endif
