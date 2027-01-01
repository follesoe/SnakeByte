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
        var said: [Press] = [], heading = Direction.up

        init() {
            controls.heading = { [unowned self] _ in heading }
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

    @Test("A and B choose and go back, and X and Y do nothing") func round() async throws {
        let listener = Listener()
        for button in [\GCExtendedGamepad.buttonA, \.buttonB, \.buttonX, \.buttonY, \.buttonMenu] { try await listener.press(button) }
        #expect(listener.said == [.select, .back, .menu] && listener.heading == .up)
    }

    @Test("A thumb that rolls over the cross does not have to let go") func thumb() async throws {
        let listener = Listener()
        try await listener.cross(1, 0)
        try await listener.cross(1, 1)
        #expect(listener.said == [.right, .up])
        try await listener.cross(0, 0)
        #expect(listener.said.count == 2)
    }
}
