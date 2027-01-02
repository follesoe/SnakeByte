import RealityKit
import SnakeByteKit
import SwiftUI

#if os(macOS)
/// Keeps the screen of a Mac from going dark by itself.
@MainActor final class ScreenLight {
    private var activity: (any NSObjectProtocol)?

    func stays(_ isOn: Bool) {
        guard isOn != (activity != nil) else { return }
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        activity = isOn ? ProcessInfo.processInfo.beginActivity(options: .idleDisplaySleepDisabled, reason: "Somebody plays") : nil
    }
}
#endif

#if !os(visionOS)
struct GameView: View {
    @Environment(Play.self) private var play
    @Environment(\.scenePhase) private var phase
    #if os(macOS)
    @State private var light = ScreenLight()
    #endif

    var body: some View {
        GeometryReader { free in
            GeometryReader { room in picture(room, keyboard: max(0, free.safeAreaInsets.bottom - room.safeAreaInsets.bottom)) }
                .ignoresSafeArea(.keyboard)
        }
        .background(.black)
        #if os(iOS)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .defersSystemGestures(on: .all)
        .modifier(Folding())
        #endif
        .modifier(Keys())
        .task { await play.load() }
        .onChange(of: phase) { _, phase in play.isInFront(phase == .active) }
        // whoever plays with a controller touches neither the screen nor the keys, and it must not go dark for that
        #if os(iOS) || os(tvOS)
        .onChange(of: play.page) { _, page in UIApplication.shared.isIdleTimerDisabled = page == .maze || page == .duel }
        #elseif os(macOS)
        .onChange(of: play.page) { _, page in light.stays(page == .maze || page == .duel) }
        #endif
    }

    /// The keyboard lies over the picture, which does not make room for it.
    private func picture(_ room: GeometryProxy, keyboard: CGFloat) -> some View {
        let size = CGSize(width: room.size.width + room.safeAreaInsets.leading + room.safeAreaInsets.trailing, height: room.size.height + room.safeAreaInsets.top + room.safeAreaInsets.bottom)
        // the camera and the fold are only known to a view that goes all the way out to them
        return GeometryReader { screen in
            let hardware = screen.hardware
            let plan = Plan(
                size, room.safeAreaInsets, unit: Self.unit(room.size), lines: play.titleLines, keyboard: keyboard, hidden: hardware.hidden, fold: hardware.fold,
                duel: play.match?.mode)
            ZStack(alignment: .topLeading) {
                StageView(plan: plan)
                    .frame(width: plan.stage.width, height: plan.stage.height)
                if plan.hasHalves {
                    SecondStageView(plan: plan)
                        .frame(width: plan.halves[1].width, height: plan.halves[1].height)
                        .offset(x: plan.halves[1].minX, y: plan.halves[1].minY)
                    HalvesView(plan: plan)
                } else if let board = plan.board {
                    PictureSigns(plan: plan)
                        .frame(width: plan.stage.width, height: plan.stage.height)
                    Board(plan: plan)
                        .frame(width: board.width, height: board.height)
                        .offset(x: board.minX, y: board.minY)
                } else {
                    Signs(plan: plan).padding(plan.insets)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
    }

    static func unit(_ size: CGSize) -> CGFloat {
        #if os(tvOS)
        1.5
        #else
        min(max(0.92, min(size.height / 720, size.width / 960)), 2)
        #endif
    }

}

/// The picture itself, and the fingers on it
private struct StageView: View {
    let plan: Plan
    @Environment(Play.self) private var play
    @State private var updates: EventSubscription?

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.renderingEffects.antialiasing = .multisample4X
            content.add(play.stage.root)
            updates = content.subscribe(to: SceneEvents.Update.self) { event in
                #if DEBUG
                if let meter = Meter.shared { return meter.measure("\(play.page), dark \(play.isDark)") { play.frame(event.deltaTime) } }
                #endif
                play.frame(event.deltaTime)
            }
        }
        .modifier(Drawn(size: plan.stage.size, screen: plan.size))
        .onChange(of: plan, initial: true) { play.stage.fit(plan) }
        .modifier(Fingers())
    }
}

/// The maze of the second player, when each has one
private struct SecondStageView: View {
    let plan: Plan
    @Environment(Play.self) private var play

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.renderingEffects.antialiasing = .multisample4X
            if let stage = play.second { content.add(stage.root) }
        }
        .modifier(Drawn(size: plan.halves[1].size, screen: plan.size))
        .onChange(of: plan, initial: true) { play.second?.fit(aspect: plan.halves[1].width / max(1, plan.halves[1].height), plan.covered(half: 1)) }
        .modifier(Fingers())
    }
}

/// The world is drawn with as many points as there is time for, and shown as large as it has to be. A Mac has the time for all.
private struct Drawn: ViewModifier {
    let size: CGSize, screen: CGSize
    #if os(tvOS) || os(iOS)
    @Environment(Play.self) private var play
    @Environment(\.displayScale) private var scale
    #endif

    func body(content: Content) -> some View {
        #if os(tvOS) || os(iOS)
        let points = screen.width * screen.height * scale * scale, share = play.drawing.detail.share(of: points)
        content
            .frame(width: size.width * share, height: size.height * share)
            .scaleEffect(1 / share, anchor: .topLeading)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .onChange(of: points, initial: true) { play.drawing.screen = points }
        #else
        content
        #endif
    }
}

/// Swipes and taps, wherever there is nothing else to touch
struct Fingers: ViewModifier {
    @Environment(Play.self) private var play
    #if !os(tvOS)
    // the first word comes soon, and a thumb that only goes in an arc says nothing more
    @State private var swipe = Swipe(reach: 8, again: 14)
    #endif

    func body(content: Content) -> some View {
        #if os(tvOS)
        content
        #else
        content
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { finger in
                    let place = SIMD2(Float(finger.location.x), Float(finger.location.y))
                    let origin = SIMD2(Float(finger.startLocation.x), Float(finger.startLocation.y))
                    if let direction = swipe.move(to: place, since: origin, heading: play.heading) { play.swipe(direction) }
                }
                .onEnded { finger in
                    let way = finger.translation
                    let hasSteered = play.page == .maze && swipe.hasSpoken
                    if !hasSteered, max(abs(way.width), abs(way.height)) < 10 { play.tap() }
                    swipe.lift()
                }
        )
        #endif
    }
}

/// Words in the picture, for a short time
private struct BannerPlace: View {
    let plan: Plan
    @Environment(Play.self) private var play

    var body: some View {
        if let banner = play.page == .maze ? play.banner : play.page == .duel ? play.match?.banner : nil, banner.seconds != 0 {
            let unit = plan.unit, isInMiddle = plan.isStrip || plan.fold != nil
            BannerView(banner: banner)
                .id(banner.id)
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
                .frame(maxHeight: .infinity, alignment: banner.isLow ? .bottom : isInMiddle ? .center : .top)
                .padding(.top, isInMiddle || banner.isLow ? 0 : 150 * unit)
                .padding(.bottom, banner.isLow ? (plan.isHigh ? 0.2 * plan.size.height : 30 * unit) : 0)
                .allowsHitTesting(false)
        }
    }
}

/// Dark while a maze is built
struct Curtain: View {
    /// Only for one of two mazes
    var isDark: Bool?
    @Environment(Play.self) private var play

    var body: some View {
        let isDark = isDark ?? play.isDark
        Color.black
            .opacity(isDark ? 1 : 0)
            .animation(.easeInOut(duration: isDark ? 0.22 : 0.4), value: isDark)
            .padding(-200)
            .allowsHitTesting(false)
    }
}

/// The little that lies over the picture when there is a board for the rest
private struct PictureSigns: View {
    let plan: Plan
    @Environment(Play.self) private var play

    var body: some View {
        ZStack {
            if play.page == .roof { RoofView(words: play.roofWords, stage: min(4, play.numbers.stage + 1)) }
            if play.page == .name, plan.isOnTable { NameView().id(play.writer) }
            BannerPlace(plan: plan)
            Curtain().clipped()
        }
        .animation(.easeOut(duration: 0.2), value: play.banner)
        .animation(.easeOut(duration: 0.2), value: play.match?.banner)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.unit, plan.unit)
        .environment(\.zone, play.zone)
    }
}

#if os(iOS)
/// It takes both hands to open or to fold a phone, and the maze goes to another place. The snake waits for that.
private struct Folding: ViewModifier {
    @Environment(Play.self) private var play

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { before, now in
                if let before = before.hinge, let now = now.hinge, before.status != now.status { play.pause() }
            }
        } else {
            content
        }
    }
}
#endif

/// Everything that lies over the picture
struct Signs: View {
    let plan: Plan
    @Environment(Play.self) private var play
    private var unit: CGFloat { plan.unit }

    var body: some View {
        ZStack {
            switch play.page {
            case .loading: EmptyView()
            case .title: title
            case .maze, .paused:
                numbers
                if play.page == .paused { PausedView(isLow: plan.isLow) }
            case .duel: numbers
            case .help: HelpView(hands: play.hands, isWide: !plan.isHigh)
            case .privacy: PrivacyView(isWide: !plan.isHigh)
            case .two: TwoView(isFlat: plan.isLow)
            case .won:
                numbers
                if let match = play.match { WonView(match: match, isLow: plan.isLow) }
            case .climbs: PausedView(isLow: plan.isLow, title: "Your climbs")
            case .tower:
                // on a small screen they are in the way
                if play.isAtTower && !(plan.isStrip && plan.isLow) { numbers }
                TowerView(isFlat: plan.isLow)
            case .result: if let result = play.result { ResultView(result: result) }
            case .name: NameView(isFlat: plan.hasFlatName).id(play.writer).padding(.bottom, plan.keyboard)
            case .scores:
                ScoresView(scores: play.highScores, mine: play.mine, choices: play.choices, chosen: play.choice, isFlat: !plan.isHigh && plan.isLow)
            case .roof:
                RoofView(words: play.roofWords, stage: min(4, play.numbers.stage + 1))
                    .padding(plan.isHigh ? .top : .horizontal, plan.corner.map { plan.isHigh ? $0.maxY : $0.width } ?? 0)
            }
            BannerPlace(plan: plan)
            Curtain()
        }
        .animation(.easeOut(duration: 0.2), value: play.banner)
        .animation(.easeOut(duration: 0.2), value: play.match?.banner)
        .animation(.easeOut(duration: 0.2), value: play.page)
        .padding(plan.edge)
        .environment(\.unit, plan.unit)
        .environment(\.zone, play.zone)
    }

    private var numbers: some View {
        Group {
            if let race = play.match as? Race {
                DuelNumbers(sides: race.sides, isStrip: plan.isStrip, isNarrow: plan.isLow && !plan.isStrip)
            } else {
                NumbersView(numbers: play.numbers, best: play.best, isStrip: plan.isStrip, isNarrow: plan.isLow && !plan.isStrip)
            }
        }
            .padding(.leading, plan.besideCamera.leading)
            .padding(.trailing, plan.besideCamera.trailing)
            .frame(maxHeight: .infinity, alignment: .top)
            .allowsHitTesting(false)
            .overlay(alignment: .bottomLeading) {
                if let map = play.map, play.match == nil { MapView(map: map).allowsHitTesting(false) }
            }
            #if os(iOS)
            .overlay(alignment: .bottomTrailing) {
                if [.maze, .duel].contains(play.page) { PauseButton() }
            }
            #elseif DEBUG && os(macOS)
            .overlay(alignment: .bottomTrailing) { if Poster.hasPause { PauseButton() } }
            #endif
    }

    private var title: some View {
        ZStack(alignment: .bottom) {
            MenuView(choices: play.choices, chosen: play.choice)
                .padding(plan.margin * unit)
                .plate()
                .padding(.bottom, 30 * unit)
                .padding(.leading, plan.isHigh ? 0 : plan.besideCamera.leading)
                .frame(maxWidth: .infinity, alignment: plan.isHigh ? .center : .leading)
            Sign(verbatim: "© 2026 Jonas Follesø", size: 10)
                .padding(.bottom, 4 * unit)
                .frame(maxWidth: .infinity, alignment: plan.isHigh ? .center : .trailing)
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}

#endif

/// Keys, and the remote of the Apple TV
struct Keys: ViewModifier {
    @Environment(Play.self) private var play
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        #if os(tvOS)
        content
            .focusable(play.page != .name)
            .focused($isFocused)
            .onMoveCommand { direction in
                switch direction {
                case .up: play.move(.up)
                case .down: play.move(.down)
                case .left: play.move(.left)
                case .right: play.move(.right)
                @unknown default: break
                }
            }
            .onTapGesture { play.select() }
            .onPlayPauseCommand { play.press(.menu) }
            .onExitCommand(perform: play.page == .title ? nil : { play.press(.back) })
            .onAppear { isFocused = true }
            .onChange(of: play.page) { isFocused = play.page != .name }
        #else
        content
            .focusable(play.page != .name)
            .focusEffectDisabled()
            .focused($isFocused)
            .onKeyPress(phases: .down) { key in
                guard play.page != .name, let press = Self.press(key) else { return .ignored }
                play.press(press, from: [.upArrow, .downArrow, .leftArrow, .rightArrow].contains(key.key) ? .arrows : .letters)
                return .handled
            }
            .onAppear { isFocused = true }
            .onChange(of: play.page) { isFocused = play.page != .name }
        #endif
    }

    #if !os(tvOS)
    static func press(_ key: KeyPress) -> Press? {
        switch key.key {
        case .upArrow: return .up
        case .downArrow: return .down
        case .leftArrow: return .left
        case .rightArrow: return .right
        case .return, .space: return .select
        case .escape: return .menu
        default: break
        }
        // the hand on W A S D, and the original's own I J K M
        switch key.characters.lowercased() {
        case "w", "i": return .up
        case "a", "j": return .left
        case "s", "m": return .down
        case "d", "k": return .right
        case "p": return .menu
        default: return nil
        }
    }
    #endif
}
