#if !os(visionOS)
import SnakeByteKit
import SwiftUI
import simd
import Testing
@testable import SnakeByte

/// Where things go, also on a phone that folds. The sizes are those of the iPhone Duo in the simulator.
struct PlanTests {
    private func plan(
        _ wide: CGFloat, _ high: CGFloat, _ insets: EdgeInsets = EdgeInsets(), keyboard: CGFloat = 0, hidden: [CGRect] = [], fold: CGRect? = nil,
        duel: Match.Mode? = nil
    ) -> Plan {
        Plan(CGSize(width: wide, height: high), insets, unit: 0.92, lines: 2, keyboard: keyboard, hidden: hidden, fold: fold, duel: duel)
    }

    @Test("A phone that is not folded has the picture on all of the screen")
    func flat() {
        let plan = plan(951, 669, EdgeInsets(top: 0, leading: 0, bottom: 34, trailing: 0))
        #expect(plan.stage == CGRect(x: 0, y: 0, width: 951, height: 669))
        #expect(plan.board == nil && !plan.isOnTable && plan.besideCamera == (0, 0))
    }

    @Test("On a table the picture is on the half that stands, and the board on the half that lies")
    func table() throws {
        let plan = plan(669, 951, fold: CGRect(x: 0, y: 455.5, width: 669, height: 40)), board = try #require(plan.board)
        #expect(plan.isOnTable && plan.stage.maxY == 475.5 && plan.stage.width == 669)
        #expect(board.minY == plan.stage.maxY && board.maxY == 951)
        // neither the wall around the board nor the maze is in the crease
        #expect(plan.boardEdge.top >= 20)
        #expect(CGFloat(plan.covered.bottom) * plan.stage.height >= 20)
    }

    @Test("Held as a book, the picture is on the left and the board on the right")
    func book() throws {
        let plan = plan(951, 669, fold: CGRect(x: 455.5, y: 0, width: 40, height: 669)), board = try #require(plan.board)
        #expect(!plan.isOnTable && plan.stage.maxX == 475.5 && plan.stage.height == 669)
        #expect(board.minX == plan.stage.maxX && board.maxX == 951)
        #expect(plan.boardEdge.leading >= 20)
        #expect(CGFloat(min(plan.covered.left, plan.covered.right)) * plan.stage.width >= 20)
    }

    @Test("Numbers and name keep clear of a camera in the corner")
    func camera() {
        let left = plan(678, 466, EdgeInsets(top: 0, leading: 84, bottom: 34, trailing: 0), hidden: [CGRect(x: 0, y: 0, width: 84, height: 82)])
        #expect(left.insets.leading + left.edge.leading + left.besideCamera.leading >= 84 && left.besideCamera.trailing == 0)
        #expect(left.title.minX * 678 >= 84)

        let right = plan(466, 678, EdgeInsets(top: 84, leading: 0, bottom: 34, trailing: 0), hidden: [CGRect(x: 384, y: 0, width: 82, height: 84)])
        #expect(466 - right.insets.trailing - right.edge.trailing - right.besideCamera.trailing <= 384 && right.besideCamera.leading == 0)
        #expect(right.title.minY * 678 >= 84)
    }

    @Test("The name of the game is large on every screen, however long the menu is, and never behind it", arguments: [
        (874, 402, 62, 21), (812, 375, 50, 21), (667, 375, 0, 0), (402, 874, 0, 34), (375, 667, 0, 0), (1194, 834, 0, 20), (800, 600, 0, 0), (1280, 720, 0, 0),
    ])
    func name(wide: Double, high: Double, side: Double, bottom: Double) {
        let room = CGSize(width: wide, height: high), insets = EdgeInsets(top: 0, leading: side, bottom: bottom, trailing: side), unit = GameView.unit(room)
        for lines in 4...7 {
            let plan = Plan(room, insets, unit: unit, lines: lines), title = plan.title
            #expect(min(title.width * wide, title.height * high * 30 / 16) >= 200 * unit, "\(lines) lines: \(title)")
            #expect(title.minX * wide >= side - 20 && title.maxX * wide <= wide - side + 20 && title.minY >= 0)
            let menuTop = high - bottom - (CGFloat(lines) * MenuView.line + 26 + 2 * plan.margin) * unit
            let menuEnd = plan.isHigh ? wide : side + plan.edge.leading + (MenuView.width + 2 * plan.margin) * unit
            #expect(title.maxY * high <= menuTop + 1 || title.minX * wide >= menuEnd, "\(lines) lines: \(title)")
        }
    }

    @Test("The keyboard does not move the picture, and a low screen has a flat page for the name")
    func keyboard() {
        let without = plan(874, 402, EdgeInsets(top: 0, leading: 62, bottom: 21, trailing: 62))
        let with = plan(874, 402, EdgeInsets(top: 0, leading: 62, bottom: 21, trailing: 62), keyboard: 200)
        #expect(without.covered == with.covered && without.stage == with.stage)
        #expect(with.hasFlatName && !without.hasFlatName)
        #expect(!plan(402, 874, EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0), keyboard: 300).hasFlatName)
    }

    /// The button for the pause asks for it
    @MainActor private static let play = Play(shop: Shop(isThere: false))

    /// How large a sign is when it takes no more room than it needs
    @MainActor private func size(_ sign: some View, unit: CGFloat, in play: Play? = nil) -> CGSize {
        let picture = ImageRenderer(content: sign.fixedSize().environment(play ?? Self.play).environment(\.unit, unit).environment(\.isStill, true)).cgImage
        return CGSize(width: picture?.width ?? 9999, height: picture?.height ?? 9999)
    }

    @Test("Side by side, each maze lies free in its half, and nothing of it is under the numbers", arguments: [
        (874, 402, 0, 62, 21), (402, 874, 62, 0, 34), (667, 375, 0, 0, 0), (375, 667, 20, 0, 0), (1194, 834, 24, 0, 20), (834, 1194, 24, 0, 20),
        (951, 669, 0, 0, 34), (1280, 720, 0, 0, 0), (1920, 1080, 60, 80, 60),
    ])
    @MainActor func halves(wide: Double, high: Double, top: Double, side: Double, bottom: Double) {
        let room = CGSize(width: wide, height: high), insets = EdgeInsets(top: top, leading: side, bottom: bottom, trailing: side)
        let plan = Plan(room, insets, unit: GameView.unit(room), lines: 2, duel: .apart), halves = plan.halves
        #expect(halves[0].intersection(halves[1]).isEmpty && abs(halves[0].width - halves[1].width) + abs(halves[0].height - halves[1].height) < 0.01 && plan.stage == halves[0] && plan.board == nil)
        let most = Race.Side(eaten: 13, won: 3, left: 10, extra: 3, time: 0.5, gateIsOpen: false)
        for i in 0..<2 {
            let half = halves[i], edge = plan.halfEdge(i), numbers = size(HalfNumbers(player: i, side: most, hasPause: i == 1, isTight: plan.isTight(for: HalfNumbers.width)), unit: plan.unit)
            #expect(numbers.width <= half.width - edge.leading - edge.trailing && numbers.height <= HalfNumbers.height * plan.unit + 1)
            // and the same for all that one player has, however good somebody is
            for (score, extra, gateIsOpen) in [(0, 0, false), (999_995, 3, false), (88_888, 0, true)] {
                var all = Play.Numbers()
                (all.score, all.lives, all.maze, all.extra, all.gateIsOpen) = (score, 28, 28, extra, gateIsOpen)
                let strip = size(ClimberNumbers(player: i, numbers: all, hasPause: i == 1, isTight: plan.isTight(for: ClimberNumbers.width)), unit: plan.unit)
                #expect(strip.width <= half.width - edge.leading - edge.trailing && strip.height <= HalfNumbers.height * plan.unit + 1, "\(score): \(strip.width) in \(half.width - edge.leading - edge.trailing)")
            }
            let covered = plan.covered(half: i)
            for at in field(aspect: half.width / half.height, covered) {
                let x = at.x * half.width, y = at.y * half.height
                #expect(y > edge.top + HalfNumbers.height * plan.unit && y < half.height - (i == 1 || wide > high ? bottom : 0))
                // on a phone on its side the camera takes the first 50 points
                #expect(x > (i == 0 && side > 0 ? 50 : 0) && x < half.width - (i == 1 && side > 0 ? 50 : 0))
            }
        }
    }

    @Test("The menu for two, and who has won, fit on every phone", arguments: [
        (874, 402, 62, 21), (812, 375, 50, 21), (667, 375, 0, 0), (402, 874, 0, 34), (375, 667, 0, 0), (1280, 720, 0, 0),
    ])
    @MainActor func pagesForTwo(wide: Double, high: Double, side: Double, bottom: Double) {
        let play = Play(shop: Shop(isThere: false))
        play.meet(controllers: 2)
        play.take(.two)
        let room = CGSize(width: wide, height: high), insets = EdgeInsets(top: 0, leading: side, bottom: bottom, trailing: side)
        let plan = Plan(room, insets, unit: GameView.unit(room), lines: 2)
        let menu = size(TwoView(isFlat: plan.isLow), unit: plan.unit, in: play)
        #expect(play.choices.count == 5 && menu.width <= wide - 2 * side && menu.height <= high - bottom - plan.edge.top, "\(menu)")
        let match = Climbers(minute: 1, second: 2, stages: [play.stage], sound: Sound(), controls: play.controls)
        let won = size(WonView(match: match, isLow: plan.isLow), unit: plan.unit, in: play)
        // it has three lines at most, and here it was seen with the five of the menu
        let tall = won.height - 2 * MenuView.line * plan.unit
        #expect(won.width <= wide - 2 * side && tall <= high - bottom - plan.edge.top, "\(won.width) x \(tall)")
    }

    @Test("In the same maze, the numbers of both fit into the corners or above the maze", arguments: [
        (874, 402, 62), (402, 874, 0), (375, 667, 0), (1194, 834, 0), (1280, 720, 0), (1920, 1080, 80),
    ])
    @MainActor func together(wide: Double, high: Double, side: Double) {
        let room = CGSize(width: wide, height: high), insets = EdgeInsets(top: 0, leading: side, bottom: 0, trailing: side)
        let plan = Plan(room, insets, unit: GameView.unit(room), lines: 2, duel: .together)
        let sides = [Race.Side(eaten: 10, won: 3, left: 10), Race.Side(eaten: 10, won: 3, left: 10)]
        let numbers = size(DuelNumbers(sides: sides, isStrip: plan.isStrip, isNarrow: plan.isLow && !plan.isStrip), unit: plan.unit)
        #expect(numbers.width <= wide - 2 * plan.away * plan.unit && numbers.height <= (plan.isStrip ? DuelNumbers.strip * plan.unit : plan.panel.height) + 1, "\(numbers) in \(wide - 2 * plan.away * plan.unit)")
    }

    @Test("On a television nothing that has to be read goes near the edges, and the maze keeps away from the numbers there too") func television() {
        let room = CGSize(width: 1920, height: 1080), insets = EdgeInsets(top: 60, leading: 80, bottom: 60, trailing: 80)
        let plan = Plan(room, insets, unit: 1.5, lines: 3, isTelevision: true)
        #expect(plan.edge == EdgeInsets() && plan.title.minX * room.width >= 80 && plan.title.minY * room.height >= 60)
        #expect(!plan.isStrip && CGFloat(plan.covered.signs.x) * room.width >= 80 + plan.panel.width)
        for corner in field(aspect: plan.aspect, plan.covered) { #expect(corner.x > 0 && corner.x < 1 && corner.y > 0 && corner.y < 1) }
        let two = Plan(room, insets, unit: 1.5, lines: 3, duel: .apart, isTelevision: true)
        #expect(two.halfEdge(0).leading >= 80 && two.halfEdge(1).trailing >= 80 && two.halfEdge(0).top >= 60)
    }

    @Test("On a phone that is half open each maze has a half of its own, and none lies in the fold") func foldedHalves() {
        let book = plan(951, 669, fold: CGRect(x: 455.5, y: 0, width: 40, height: 669), duel: .apart)
        #expect(book.halves[0].maxX <= 475.5 && book.halves[1].minX >= 475.5 && book.board == nil)
        #expect(CGFloat(book.covered(half: 0).right) * book.halves[0].width >= 6 && CGFloat(book.covered(half: 1).left) * book.halves[1].width >= 6)
        let table = plan(669, 951, fold: CGRect(x: 0, y: 455.5, width: 669, height: 40), duel: .apart)
        #expect(table.halves[0].maxY <= 475.5 && table.halves[1].minY >= 475.5 && table.halfEdge(1).top >= 20)
        // in the same maze the numbers go to the board, as for one player
        #expect(plan(669, 951, fold: CGRect(x: 0, y: 455.5, width: 669, height: 40), duel: .together).board != nil)
    }

    @Test("A phone that is held upright shows the depth of the maze, and its last row is still easy to read", arguments: [
        (402, 874, 62, 34), (440, 956, 62, 34), (375, 812, 50, 34), (375, 667, 20, 0),
    ])
    @MainActor func upright(wide: Double, high: Double, top: Double, bottom: Double) {
        let room = CGSize(width: wide, height: high), plan = Plan(room, EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0), unit: GameView.unit(room), lines: 2)
        var camera = Camera()
        (camera.aspect, camera.covered) = (Float(plan.aspect), plan.covered)
        #expect(camera.spare == 1)
        func at(_ x: Int, _ y: Int) -> SIMD2<Double> { SIMD2<Double>(camera.shot.place(of: World.middle(Cell(x, y)), aspect: Float(plan.aspect))) * SIMD2(wide, high) }
        let first = at(Maze.width, Maze.height).x - at(1, Maze.height).x, last = at(Maze.width, 1).x - at(1, 1).x
        #expect(first > 0.92 * wide && 0.80...0.90 ~= last / first, "\(first), \(last)")
        #expect(at(10, 2).y - at(10, 1).y > 0.0215 * wide)
        // all of it is below the numbers and above the end of the picture
        for corner in field(aspect: plan.aspect, plan.covered) {
            #expect(corner.y > CGFloat(plan.covered.top) && corner.y < 1 - CGFloat(plan.covered.bottom) && corner.x > 0 && corner.x < 1)
        }
    }

    @Test("Where the maze needs the height, the camera is where it was", arguments: [(874, 402), (667, 375), (1194, 834), (951, 669), (1280, 720), (1920, 1080)] as [(Double, Double)])
    @MainActor func noSpare(wide: Double, high: Double) {
        let room = CGSize(width: wide, height: high)
        // half of a wide screen is not high either, but half of an iPad or of an open phone is
        for duel in [nil, Match.Mode.together, .apart] where duel != .apart || wide * 9 >= high * 16 {
            let plan = Plan(room, EdgeInsets(), unit: GameView.unit(room), lines: 2, duel: duel)
            for (size, covered) in plan.hasHalves ? [(plan.halves[0].size, plan.covered(half: 0))] : [(plan.stage.size, plan.covered)] {
                var camera = Camera()
                (camera.aspect, camera.covered) = (Float(size.width / size.height), covered)
                #expect(camera.spare == 0, "\(size) \(covered)")
            }
        }
    }

    /// The corners of the maze in the picture, from 0 to 1, wherever the snake is
    private func field(aspect: CGFloat, _ covered: Cover) -> [CGPoint] {
        var camera = Camera(), found: [CGPoint] = []
        camera.aspect = Float(aspect)
        camera.covered = covered
        for corner in [SIMD2<Float>(-14, -11), SIMD2(14, -11), SIMD2(-14, 11), SIMD2(14, 11)] {
            for _ in 0..<400 { camera.follow(Place(at: Vector(corner.x, 0, corner.y), forward: Vector(0, 0, -1)), looking: .zero, isWaiting: false, isLeaving: false, for: 1 / 60) }
            let shot = camera.shot, front = simd_normalize(shot.target - shot.eye), right = simd_normalize(simd_cross(front, Vector(0, 1, 0))), up = simd_cross(right, front)
            for at in [Vector(-14, 0, -11), Vector(14, 0, -11), Vector(-14, 0, 11), Vector(14, 0, 11)] {
                let to = at - shot.eye, half = tan(shot.opening / 2) * simd_dot(to, front)
                found.append(CGPoint(x: (1 + Double(simd_dot(to, right) / half) / aspect) / 2, y: (1 - Double(simd_dot(to, up) / half)) / 2))
            }
        }
        return found
    }

    @Test("The numbers beside the maze never lie on the field, wherever the snake is", arguments: [
        (874, 402, 62), (956, 440, 62), (812, 375, 50), (667, 375, 0), (1280, 720, 0), (1160, 720, 0), (1728, 1000, 0), (2560, 1080, 0),
    ])
    @MainActor func field(wide: Double, high: Double, side: Double) {
        let size = CGSize(width: wide, height: high), insets = EdgeInsets(top: 0, leading: side, bottom: side > 0 ? 21 : 0, trailing: side)
        let plan = Plan(size, insets, unit: GameView.unit(size), lines: 2)
        #expect(!plan.isStrip)
        // the signs are not larger than the camera thinks, with all that can be in them, and also before there is a stage
        for stage in [1, 4] {
            let numbers = Play.Numbers(score: 123_456, lives: 12, stage: stage, maze: 28, apples: 13, extra: 3, time: 0.5, gateIsOpen: false)
            let signs = ImageRenderer(content: NumbersView(numbers: numbers, best: 999_999, isStrip: false, isNarrow: plan.isLow && !plan.isStrip).frame(width: wide)
                .environment(\.unit, plan.unit).environment(\.isStill, true))
            #expect(CGFloat(signs.cgImage?.height ?? 9999) <= plan.panel.height + 1, "stage \(stage)")
        }

        var camera = Camera()
        camera.aspect = Float(plan.aspect)
        camera.covered = plan.covered
        for corner in [SIMD2<Float>(-14, -11), SIMD2(14, -11), SIMD2(-14, 11), SIMD2(14, 11)] {
            // it leans towards the snake
            for _ in 0..<400 { camera.follow(Place(at: Vector(corner.x, 0, corner.y), forward: Vector(0, 0, -1)), looking: .zero, isWaiting: false, isLeaving: false, for: 1 / 60) }
            let shot = camera.shot, front = simd_normalize(shot.target - shot.eye), right = simd_normalize(simd_cross(front, Vector(0, 1, 0))), up = simd_cross(right, front)
            for x: Float in [-14, 14] {
                for z in stride(from: Float(-11), through: 11, by: 0.25) {
                    let to = Vector(x, 0, z) - shot.eye, half = tan(shot.opening / 2) * simd_dot(to, front)
                    let at = CGPoint(x: (1 + Double(simd_dot(to, right) / half) / plan.aspect) / 2 * wide, y: (1 - Double(simd_dot(to, up) / half)) / 2 * high)
                    guard at.y < insets.top + plan.edge.top + plan.panel.height else { continue }
                    #expect(at.x > insets.leading + plan.edge.leading + plan.panel.width && at.x < wide - insets.trailing - plan.edge.trailing - plan.panel.width)
                }
            }
        }
    }
}
#endif
