import SnakeByteArt
import SnakeByteKit
import SwiftUI

/// The lines that one can choose from
struct MenuView: View {
    let choices: [Play.Choice], chosen: Int
    /// Many lines where there is little room
    var isFlat = false
    /// From one to the next
    static let line: CGFloat = 42
    /// All that is above it on a plate is not wider.
    static let width: CGFloat = 330
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit

    var body: some View {
        VStack(spacing: (isFlat ? 2 : 4) * unit) {
            ForEach(Array(choices.enumerated()), id: \.element.id) { i, choice in
                row(choice, isChosen: i == chosen)
            }
        }
        .frame(width: Self.width * unit)
    }

    @ViewBuilder private func row(_ choice: Play.Choice, isChosen: Bool) -> some View {
        let line = HStack(spacing: 10 * unit) {
            if choice.kind == .buy, let price = choice.value {
                let price = price.text()
                // in the middle, as the lines below
                HStack(spacing: 20 * unit) {
                    Sign(choice.title, size: 17)
                    // some prices are long, and that is what one wants to know
                    Sign(verbatim: price, size: min(17, 118 * CGFloat(Letters.height / max(1, Letters.width(price)))), colour: Ink.special).layoutPriority(1)
                }
            } else if let value = choice.value {
                Sign(choice.title, size: 13, colour: Ink.plain.opacity(isChosen ? 1 : 0.75))
                Spacer(minLength: 0)
                Sign(value, size: 13, colour: Ink.plain.opacity(isChosen ? 1 : 0.9))
            } else {
                Sign(choice.title, size: 19)
            }
        }
        .padding(.horizontal, 16 * unit)
        .frame(maxWidth: .infinity, minHeight: (isFlat ? 33 : Self.line - 4) * unit)
        .background { Choosable(isChosen: isChosen) }
        .contentShape(.rect(cornerRadius: 7 * unit))
        #if os(tvOS)
        line
        #else
        Button { play.take(choice.kind) } label: { line }
            .buttonStyle(.plain)
            .focusable(false)
            .hoverEffect(.automatic)
            .accessibilityValue(choice.value?.text() ?? "")
        #endif
    }
}

#if os(macOS)
extension View {
    /// Only where a finger or an eye points
    func hoverEffect(_ effect: MacHover) -> some View { self }
}

enum MacHover { case automatic }
#endif

/// Where the free part ends
struct TowerView: View {
    /// On a phone that lies on its side
    let isFlat: Bool
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit

    var body: some View {
        let rest = Maze.count - Shop.free
        VStack(spacing: (isFlat ? 10 : 16) * unit) {
            Sign("The way goes on", size: isFlat ? 20 : 23)
            VStack(spacing: 9 * unit) {
                Sign("The first \(Shop.free) mazes are free.", size: 12)
                Sign("\(rest) more lead up to the roof.", size: 12)
                Sign("Pay once, for all your devices.", size: 12)
            }
            Group {
                if let words = play.shop.isBusy ? "One moment" : play.shop.words { Sign(words, size: 12, colour: Ink.special) } else { Color.clear }
            }
            .frame(height: 14 * unit)
            MenuView(choices: play.choices, chosen: play.choice)
                .opacity(play.shop.isBusy ? 0.4 : 1)
        }
        .frame(width: MenuView.width * unit)
        .padding((isFlat ? 14 : 24) * unit)
        .plate()
    }
}

struct ResultView: View {
    let result: Play.Result
    @State private var shown = 0.0
    @State private var isTold = false
    @Environment(\.isStill) private var isStill
    @Environment(\.unit) private var unit

    var body: some View {
        VStack(spacing: 16 * unit) {
            Sign(Self.time(result.seconds), size: 19)
            Sign("And in that time scored", size: 14, colour: Ink.plain.opacity(0.8))
            Counting(value: isStill ? Double(result.score) : shown).padding(.vertical, 12 * unit)
            Sign("Points", size: 14)
            Rule().padding(.vertical, 6 * unit)
            Group {
                switch result.rank {
                case 1: Sign("A new high score!", size: 20, colour: Ink.special)
                case let rank?: Sign("Number \(rank) on the list!", size: 17, colour: Ink.special)
                case nil: Sign("Not enough for the list", size: 14, colour: Ink.plain.opacity(0.9))
                }
            }
            .opacity(isTold || isStill ? 1 : 0)
        }
        .padding(26 * unit)
        .frame(width: 372 * unit)
        .plate()
        .onAppear {
            withAnimation(.easeOut(duration: 1.1)) { shown = Double(result.score) }
            withAnimation(.easeOut(duration: 0.4).delay(1)) { isTold = true }
        }
    }

    static func time(_ seconds: Int) -> LocalizedStringResource {
        seconds < 60 ? "You lasted \(seconds) seconds" : "You lasted \(String(format: "%d:%02d", seconds / 60, seconds % 60))"
    }

    private struct Counting: View, @MainActor Animatable {
        var value: Double

        var animatableData: Double {
            get { value }
            set { value = newValue }
        }

        var body: some View { Sign(verbatim: "\(Int(value.rounded()))", size: 54) }
    }
}

struct NameView: View {
    /// The field and the button beside each other
    var isFlat = false
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit
    @Environment(\.language) private var language
    @FocusState private var isWriting: Bool
    #if !os(tvOS)
    @State private var selection: TextSelection?
    #endif

    var body: some View {
        @Bindable var play = play
        let row = isFlat ? AnyLayout(HStackLayout(spacing: 14 * unit)) : AnyLayout(VStackLayout(spacing: 20 * unit))
        VStack(spacing: (isFlat ? 12 : 20) * unit) {
            if let writer = play.writer {
                Sign(writer == 0 ? "Green, your name" : "Blue, your name", size: isFlat ? 17 : 20, colour: Ink.players[writer])
            } else {
                Sign("Your name", size: isFlat ? 20 : 24)
            }
            row {
                field($play.name)
                    .font(.system(size: 24 * unit, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled()
                    .foregroundStyle(isOnWhite ? Color(white: 0.12) : Ink.fresh)
                    .padding(10 * unit)
                    .background(.black.opacity(0.26))
                    .focused($isWriting)
                    .onChange(of: play.name) { _, name in
                        if name.count > HighScores.longestName { play.name = String(name.prefix(HighScores.longestName)) }
                    }
                    .onSubmit { play.finishName() }
                #if !os(tvOS)
                Button { play.finishName() } label: {
                    Sign("Done", size: 18).padding(.horizontal, 28 * unit).frame(minHeight: 44 * unit).background { Slab() }
                }
                .buttonStyle(.plain)
                #endif
            }
        }
        .padding((isFlat ? 22 : 26) * unit)
        .frame(width: (isFlat ? 480 : 372) * unit)
        .plate()
        .onAppear { isWriting = true }
    }

    /// Apple TV lights up the field that the remote is on.
    private var isOnWhite: Bool {
        #if os(tvOS)
        isWriting
        #else
        false
        #endif
    }

    private func field(_ name: Binding<String>) -> some View {
        #if os(tvOS)
        TextField(text: name, prompt: Text(Words.said("Apple eater").text(in: language)).foregroundStyle(isOnWhite ? Color(white: 0.12, opacity: 0.45) : Ink.plain.opacity(0.4))) { EmptyView() }
        #else
        // the name from the last time is there, and typing writes over it
        TextField(text: name, selection: $selection, prompt: Text(Words.said("Apple eater").text(in: language)).foregroundStyle(isOnWhite ? Color(white: 0.12, opacity: 0.45) : Ink.plain.opacity(0.4))) { EmptyView() }
            .onAppear { selection = TextSelection(range: name.wrappedValue.startIndex..<name.wrappedValue.endIndex) }
        #endif
    }
}

struct ScoresView: View {
    let scores: HighScores, mine: [HighScores.Entry.ID]
    /// Beside each other below the list, if there are any
    let choices: [Play.Choice], chosen: Int
    /// On a phone that lies on its side
    let isFlat: Bool
    @Environment(Play.self) private var play
    @Environment(\.unit) private var unit

    var body: some View {
        VStack(spacing: 0) {
            Sign("The best apple eaters", size: 18).padding(.bottom, 14 * unit)
            Rule().padding(.bottom, 6 * unit)
            ForEach(0..<HighScores.places, id: \.self) { i in
                let entry = i < scores.entries.count ? scores.entries[i] : nil, isMine = entry.map { mine.contains($0.id) } ?? false
                let colour = isMine ? Ink.special : i == 0 ? Ink.fresh : Ink.plain
                HStack(spacing: 0) {
                    Sign(verbatim: "\(i + 1)", size: 13, colour: colour.opacity(entry == nil ? 0.3 : 0.75)).frame(width: 24 * unit, alignment: .leading)
                    Sign(verbatim: entry.map { $0.name.isEmpty ? "-" : $0.name } ?? "-", size: 13, colour: colour.opacity(entry == nil ? 0.3 : 1))
                    Spacer(minLength: 0)
                    if let entry {
                        Sign(verbatim: String(format: "%d:%02d", entry.seconds / 60, entry.seconds % 60), size: 11, colour: colour.opacity(0.7))
                        Sign(verbatim: "\(entry.score)", size: 14, colour: colour).frame(width: 92 * unit, alignment: .trailing)
                    }
                }
                .frame(height: (isFlat ? 27 : 33) * unit)
                .padding(.horizontal, 10 * unit)
                .background(isMine ? Ink.special.opacity(0.16) : .clear)
                .accessibilityElement(children: .combine)
            }
            if !choices.isEmpty {
                Rule().padding(.vertical, 8 * unit)
                HStack(spacing: 6 * unit) {
                    ForEach(Array(choices.enumerated()), id: \.element.id) { i, choice in button(choice, isChosen: i == chosen) }
                }
            }
        }
        .padding(24 * unit)
        .frame(width: 400 * unit)
        .plate()
    }

    @ViewBuilder private func button(_ choice: Play.Choice, isChosen: Bool) -> some View {
        let sign = Sign(choice.title, size: 12)
            .padding(.horizontal, 9 * unit)
            .frame(maxWidth: choices.count == 2 ? .infinity : nil, minHeight: 40 * unit)
            .background { Choosable(isChosen: isChosen, isAlone: true) }
            .contentShape(.rect)
        #if os(tvOS)
        sign
        #else
        Button { play.take(choice.kind) } label: { sign }
            .buttonStyle(.plain)
            .focusable(false)
            .hoverEffect(.automatic)
        #endif
    }
}

/// For fingers
struct PauseButton: View {
    @Environment(Play.self) private var play
    @Environment(\.zone) private var zone
    @Environment(\.unit) private var unit

    var body: some View {
        Button { play.pause() } label: {
            HStack(spacing: 6 * unit) {
                ForEach(0..<2, id: \.self) { _ in Rectangle().frame(width: 6 * unit, height: 20 * unit) }
            }
            .foregroundStyle(Ink.plain)
            .frame(width: 48 * unit, height: 48 * unit)
            .offset(y: -2.5 * unit)
            .background { Slab(colour: Clay.all[zone].cap, side: Clay.all[zone].side) }
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel("Pause")
    }
}

/// Words in the middle of the picture, for a short time
struct BannerView: View {
    let banner: Play.Banner
    @Environment(\.unit) private var unit

    var body: some View {
        let colour = switch banner.mood {
        case .good: Ink.plain
        case .special: Ink.special
        case .bad: Ink.bad
        case .plain: Ink.plain
        }
        VStack(spacing: 14 * unit) {
            fitting(.said(banner.text), [32, 28, 25, 22, 19, 16, 13], colour)
            if let below = banner.below { fitting(below, [16, 14, 12, 10], colour) }
        }
        .padding(.vertical, 18 * unit)
        .padding(.horizontal, 12 * unit)
        .accessibilityElement(children: .combine)
    }

    /// Words that are wider than the screen would push the whole picture aside.
    private func fitting(_ text: Words, _ sizes: [CGFloat], _ colour: Color) -> some View {
        ViewThatFits(in: .horizontal) {
            ForEach(sizes, id: \.self) { Sign(text, size: $0, colour: colour) }
        }
    }
}

/// At the end of the climb
struct RoofView: View {
    let words: Int, stage: Int
    @Environment(\.unit) private var unit
    @Environment(\.language) private var language

    var body: some View {
        GeometryReader { room in
            let text = Words.said("Congratulations"), size = min(40, room.size.width / unit * 0.86 / max(15.4, CGFloat(Letters.blocks(text.text(in: language)).columns) / 7))
            VStack {
                if words > 0 { Sign(text, size: size).transition(.opacity.combined(with: .scale(scale: 0.8))) }
                Spacer()
                VStack(spacing: 16 * unit) {
                    if words >= 2 {
                        Sign(words == 2 ? "You have climbed the mountain" : "New apples have fallen", size: min(19, size))
                        Sign("Go on to stage \(stage)", size: min(14, size))
                    }
                }
                .padding(18 * unit)
                .background(.black.opacity(words >= 2 ? 0.4 : 0), in: .rect(cornerRadius: 12 * unit))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 40 * unit)
        }
        .animation(.easeOut(duration: 0.6), value: words)
    }
}
