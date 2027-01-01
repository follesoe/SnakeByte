import SnakeByteArt
import SnakeByteKit
import SwiftUI

#if !os(visionOS)
/// On a phone that is half open: everything that otherwise lies over the picture, on the lower or the right half. A finger on it
/// steers the snake and covers nothing of the maze.
struct Board: View {
    let plan: Plan
    @Environment(Play.self) private var play
    private var unit: CGFloat { plan.unit }

    var body: some View {
        let board = plan.board ?? .zero, isWide = board.width > board.height
        ZStack {
            BoardPlate(edge: plan.boardEdge).modifier(Fingers())
            content(isWide: isWide)
                .padding((plan.margin + 8) * unit)
                .padding(plan.boardEdge)
        }
        .animation(.easeOut(duration: 0.2), value: play.page)
        .environment(\.unit, unit)
        .environment(\.zone, play.zone)
        .environment(\.isOnPlate, true)
        .environment(\.isOnBoard, true)
    }

    @ViewBuilder private func content(isWide: Bool) -> some View {
        switch play.page {
        case .maze, .paused, .roof, .duel, .won: numbers(isWide: isWide)
        // the keyboard needs this half on a table
        case .name where plan.isOnTable: EmptyView()
        // there is more room than over the picture
        default: page(isWide: isWide).environment(\.unit, unit * 1.1)
        }
    }

    @ViewBuilder private func page(isWide: Bool) -> some View {
        switch play.page {
        case .title:
            VStack(spacing: 0) {
                MenuView(choices: play.choices, chosen: play.choice).frame(maxHeight: .infinity)
                Sign(verbatim: "© 2026 Jonas Follesø", size: 10)
            }
        case .climbs: menu("Your climbs")
        case .help: HelpView(hands: play.hands, isWide: isWide)
        case .privacy: PrivacyView(isWide: isWide)
        case .two: TwoView(isFlat: isWide)
        case .tower: TowerView(isFlat: isWide)
        case .result: if let result = play.result { ResultView(result: result) }
        case .name: NameView(isFlat: plan.hasFlatName).id(play.writer).padding(.bottom, plan.keyboard)
        case .scores: ScoresView(scores: play.highScores, mine: play.mine, choices: play.choices, chosen: play.choice, isFlat: isWide)
        default: EmptyView()
        }
    }

    @ViewBuilder private func numbers(isWide: Bool) -> some View {
        if let race = play.match as? Race {
            // the middle is free for the menu
            HStack(alignment: .top, spacing: 0) {
                DuelPanel(player: 0, side: race.sides[0])
                Spacer()
                DuelPanel(player: 1, side: race.sides[1])
            }
            .environment(\.duelWidth, 150)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
            .overlay(alignment: .bottomTrailing) { if play.page == .duel { PauseButton() } }
            .overlay(alignment: isWide ? .center : .bottom) {
                if play.page == .paused { PausedView(isLow: true) }
                if play.page == .won { WonView(match: race, isLow: true) }
            }
        } else if play.page == .paused {
            BoardNumbers(numbers: play.numbers, best: play.best, isWide: isWide) { menu("Paused") }
        } else {
            BoardNumbers(numbers: play.numbers, best: play.best, isWide: isWide) { EmptyView() }
                .allowsHitTesting(false)
                .overlay(alignment: .bottomTrailing) { if play.page == .maze { PauseButton() } }
        }
    }

    private func menu(_ title: LocalizedStringResource) -> some View {
        VStack(spacing: 14 * unit) {
            Sign(title, size: 26)
            MenuView(choices: play.choices, chosen: play.choice)
        }
    }
}

/// The board itself, all the way out to the edges
private struct BoardPlate: View {
    let edge: EdgeInsets
    @Environment(\.zone) private var zone

    var body: some View {
        ZStack {
            Clay.all[zone].side
            WallPlate().padding(edge)
        }
    }
}
#endif
