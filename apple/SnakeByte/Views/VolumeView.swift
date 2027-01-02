#if os(visionOS)
import RealityKit
import SnakeByteKit
import SwiftUI

/// The maze as a model on the table, with the signs around it
struct VolumeView: View {
    /// In metres
    static let size = Size3D(width: 1.16, height: 0.64, depth: 1.02)

    @Environment(Play.self) private var play
    @Environment(\.scenePhase) private var phase
    @State private var updates: EventSubscription?
    @State private var swipe = Swipe(reach: 32)
    private let unit: CGFloat = 1.25

    var body: some View {
        RealityView { content in
            let stage = play.stage
            // the hands need something to take hold of
            stage.root.components.set(CollisionComponent(shapes: [.generateBox(width: 1.1, height: 0.12, depth: 0.95)]))
            stage.root.components.set(InputTargetComponent())
            // leaning towards the player, so that one looks into the maze also when sitting
            stage.root.position.y = -Float(VolumeView.size.height) / 2 + 0.24
            stage.root.orientation = simd_quatf(angle: 0.32, axis: Vector(1, 0, 0))
            content.add(stage.root)
            updates = content.subscribe(to: SceneEvents.Update.self) { event in
                #if DEBUG
                if play.isPosed { return }
                #endif
                play.frame(event.deltaTime)
            }
        }
        .gesture(
            DragGesture(minimumDistance: 0).targetedToAnyEntity()
                .onChanged { hand in
                    let way = Swipe.flat(SIMD3<Float>(hand.gestureValue.translation3D.vector))
                    let origin = Swipe.flat(SIMD3<Float>(hand.gestureValue.startLocation3D.vector))
                    if let direction = swipe.move(to: way, since: origin, heading: play.heading) { play.swipe(direction) }
                }
                .onEnded { hand in
                    let way = hand.gestureValue.translation3D
                    if max(abs(way.x), abs(way.y), abs(way.z)) < 14 { play.tap() }
                    swipe.lift()
                }
        )
        .ornament(attachmentAnchor: .scene(.topBack)) {
            Group {
                if [.maze, .paused].contains(play.page) || play.isAtTower {
                    VStack(spacing: 8 * unit) {
                        HStack(alignment: .top, spacing: 10 * unit) {
                            NumbersView(numbers: play.numbers, best: play.best, isStrip: true)
                                .frame(width: 800 * unit, height: NumbersView.strip * unit)
                            if play.page == .maze { PauseButton() }
                        }
                        ZStack {
                            if play.page == .maze, let banner = play.banner, banner.seconds != 0 { BannerView(banner: banner).id(banner.id) }
                        }
                        .frame(height: 110 * unit)
                    }
                }
            }
            .environment(\.unit, unit)
            .environment(\.zone, play.zone)
        }
        .ornament(attachmentAnchor: .scene(.bottomFront), contentAlignment: .center) {
            pages
                .environment(\.unit, unit)
                .environment(\.zone, play.zone)
        }
        .modifier(Keys())
        .task { await play.load() }
        .onChange(of: phase) { _, phase in play.isInFront(phase == .active) }
    }

    @ViewBuilder private var pages: some View {
        switch play.page {
        case .loading, .maze, .two, .duel, .won: EmptyView()
        case .title: MenuView(choices: play.choices, chosen: play.choice).padding(20 * unit).plate()
        case .paused, .climbs:
            VStack(spacing: 24 * unit) {
                Sign(play.page == .paused ? "Paused" : "Your climbs", size: 36)
                MenuView(choices: play.choices, chosen: play.choice)
            }
            .padding(24 * unit)
            .plate()
        case .help: HelpView(hands: play.hands, isWide: true)
        case .privacy: PrivacyView(isWide: true)
        case .tower: TowerView(isFlat: false)
        case .result: if let result = play.result { ResultView(result: result) }
        case .name: NameView()
        case .scores: ScoresView(scores: play.highScores, mine: play.mine, choices: play.choices, chosen: play.choice, isFlat: false)
        case .roof: RoofView(words: play.roofWords, stage: min(4, play.numbers.stage + 1)).frame(width: 700 * unit, height: 260 * unit)
        }
    }
}
#endif
