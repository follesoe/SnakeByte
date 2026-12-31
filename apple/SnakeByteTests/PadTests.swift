import Foundation
import GameController
import SnakeByteKit
import Testing
@testable import SnakeByte

/// The buttons of a game controller, pressed by nobody
@Suite(.serialized) @MainActor struct PadTests {
    /// What the controls say to the game, and the snake that listens
    private final class Listener {
        let controls = Controls(), pad = GCController.withExtendedGamepad()
        var said: [Press] = [], heading = Direction.up, isInMaze = true

        init() {
            controls.isSteering = { [unowned self] in isInMaze }
            controls.heading = { [unowned self] _ in isInMaze ? heading : nil }
            controls.press = { [unowned self] press, _ in
                said.append(press)
                if let key = press.key { heading = key.steers(heading) }
            }
            controls.connect([pad])
        }

        var buttons: GCExtendedGamepad { pad.extendedGamepad! }

        /// The controls hear of it a moment later.
        func set(_ button: KeyPath<GCExtendedGamepad, GCControllerButtonInput>, _ isDown: Bool) async throws {
            buttons[keyPath: button].setValue(isDown ? 1 : 0)
            try await Task.sleep(for: .milliseconds(80))
        }

        func press(_ button: KeyPath<GCExtendedGamepad, GCControllerButtonInput>) async throws {
            try await set(button, true)
            try await set(button, false)
        }

        func cross(_ x: Float, _ y: Float) async throws {
            buttons.dpad.setValueForXAxis(x, yAxis: y)
            try await Task.sleep(for: .milliseconds(80))
        }
    }

    @Test("The buttons at the shoulders turn, and the triggers turn around") func shoulders() async throws {
        let listener = Listener()
        #expect(listener.controls.count == 1)
        try await listener.press(\.leftShoulder)
        #expect(listener.said == [.turnLeft] && listener.heading == .left)
        try await listener.press(\.rightShoulder)
        #expect(listener.said.last == .turnRight && listener.heading == .up)
        listener.said = []
        try await listener.press(\.rightTrigger)
        #expect(listener.said == [.turnRight, .turnRight] && listener.heading == .down)
        try await listener.press(\.leftTrigger)
        #expect(listener.heading == .up)
    }

    @Test("A finger that rests on a trigger does not turn, and one pull is one turn around") func triggers() async throws {
        let listener = Listener()
        for (value, turns) in [(0.05, 0), (0.3, 0), (0.6, 2), (0.4, 2), (0.9, 2), (0.1, 2), (0.7, 4), (0, 4)] as [(Float, Int)] {
            listener.buttons.leftTrigger.setValue(value)
            try await Task.sleep(for: .milliseconds(80))
            #expect(listener.said.count == turns, "at \(value)")
        }
    }

    @Test("B and X steer in a maze, and the system does not get to take them for something else") func words() async throws {
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-", "maze": "4"], forName: UserDefaults.argumentDomain)
        let play = Play(shop: Shop(isThere: false)), pad = GCController.withExtendedGamepad()
        await play.load()
        for _ in 0..<4000 where play.page != .maze || play.isDark {
            play.frame(1 / 60)
            try await Task.sleep(for: .milliseconds(3))
        }
        play.controls.connect([pad])
        for (button, word) in [(pad.extendedGamepad!.buttonX, Press.menu), (pad.extendedGamepad!.buttonB, .back)] {
            button.setValue(1)
            try await Task.sleep(for: .milliseconds(80))
            play.system(word)
            #expect(play.page == .maze)
            button.setValue(0)
        }
        // Menu pauses all the same, once, whether the system speaks before or after it
        play.system(.back)
        #expect(play.page == .maze && play.isForControls(.menu))
        play.press(.menu, from: .pad(0))
        play.system(.back)
        #expect(play.page == .paused && !play.isForControls(.menu))
        play.press(.back)
        #expect(play.page == .maze)
        // from the remote they mean what they say
        try await Task.sleep(for: .milliseconds(700))
        #expect(!play.isForControls(.menu) && play.isForControls(.turnLeft))
        play.system(.menu)
        #expect(play.page == .paused)
    }

    @Test("The round buttons are a second cross in a maze, and choose in the menus") func round() async throws {
        let listener = Listener()
        for (button, way) in [(\GCExtendedGamepad.buttonB, Press.right), (\.buttonA, .down), (\.buttonX, .left), (\.buttonY, .up)] {
            listener.said = []
            try await listener.press(button)
            #expect(listener.said == [way])
        }
        listener.isInMaze = false
        listener.said = []
        for button in [\GCExtendedGamepad.buttonA, \.buttonB, \.buttonX, \.buttonY] { try await listener.press(button) }
        #expect(listener.said == [.select, .back])
        // the one that was pressed in the menu is still down when the maze begins
        listener.said = []
        try await listener.set(\.buttonA, true)
        listener.isInMaze = true
        try await listener.set(\.buttonA, false)
        #expect(listener.said == [.select])
        try await listener.press(\.buttonMenu)
        #expect(listener.said.last == .menu)
    }

    @Test("Two thumbs take turns, and one that rolls does not have to let go") func thumbs() async throws {
        let listener = Listener()
        try await listener.cross(1, 0)
        try await listener.set(\.buttonA, true)
        #expect(listener.said == [.right, .down])
        try await listener.cross(0, 0)
        try await listener.set(\.buttonA, false)
        listener.said = []
        try await listener.cross(1, 0)
        try await listener.cross(1, 1)
        #expect(listener.said == [.right, .up])
    }
}
