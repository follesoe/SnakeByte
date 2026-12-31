import CoreHaptics
import Foundation
import GameController
import QuartzCore
import SnakeByteKit
import simd

/// What a finger, a key or a stick can say. In a maze it steers, and in a menu it chooses.
enum Press: Hashable {
    case up, left, down, right, select, back, menu
    /// To its own left or right, whichever way the snake goes
    case turnLeft, turnRight

    init(_ direction: Direction) {
        switch direction {
        case .up: self = .up
        case .left: self = .left
        case .down: self = .down
        case .right: self = .right
        }
    }

    var direction: Direction? {
        switch self {
        case .up: .up
        case .left: .left
        case .down: .down
        case .right: .right
        default: nil
        }
    }

    /// What it types in a maze, if it steers
    var key: Key? {
        switch self {
        case .turnLeft: .turnLeft
        case .turnRight: .turnRight
        default: direction.map(Key.init)
        }
    }
}

/// Game controllers, and the remote of the Apple TV. Keys and fingers come from the views.
@MainActor final class Controls {
    var press: (Press, Source) -> Void = { _, _ in }
    /// The pad of a remote goes down, and then up again when it was pressed in the middle.
    var center: (_ isDown: Bool) -> Void = { _ in }
    /// A thumb has swiped on a remote where only the ring steers.
    var swiped: () -> Void = {}
    /// Where the snake goes that listens to this one
    var heading: (Source) -> Direction? = { _ in nil }
    /// There is a snake to steer. Then the four round buttons are a second cross, for the other thumb.
    var isSteering: () -> Bool = { false }
    /// A game controller has come or gone.
    var hasChanged: () -> Void = {}
    /// Where the right stick wants to look
    private(set) var looking = SIMD2<Float>.zero
    /// When the pad of a remote last went down or up
    private(set) var pressed = Date.distantPast
    /// When a finger was last on a stick or on the remote
    private(set) var touched = Date.distantPast
    /// When a round button of a controller last went down or up to steer. The system may take it for another word.
    private(set) var steered = Date.distantPast

    /// A game controller, where its stick was, and what shakes it
    private struct Pad {
        let controller: GCController
        var stick: Direction?
        /// The cross, and the four round buttons
        var cross = Cross(), buttons = Cross()
        /// The triggers that are pulled
        var pulled: Set<Press> = []
        let engine: CHHapticEngine?
    }

    /// In the order in which they came
    private var pads: [Pad] = []
    /// The one that was used last
    private var last: ObjectIdentifier?
    /// The thumbs on the remotes
    private var thumbs: [ObjectIdentifier: Thumb] = [:]
    /// What shakes the telephone
    private var engine: CHHapticEngine?
    private var observers: [any NSObjectProtocol] = []

    init() {
        for name in [NSNotification.Name.GCControllerDidConnect, .GCControllerDidDisconnect] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.connect()
                    self?.hasChanged()
                }
            })
        }
        connect()
    }

    /// How many game controllers there are. The remote is none.
    var count: Int { pads.count }
    /// Whether there is a remote that says for itself what is done with it
    private(set) var hasRemote = false
    /// Somebody holds a stick or a pad to one side.
    var isHeld: Bool { pads.contains { $0.stick != nil || $0.cross.isDown } }

    /// Tests bring their own.
    func connect(_ there: [GCController] = GCController.controllers()) {
        hasRemote = there.contains { $0.extendedGamepad == nil && $0.microGamepad != nil }
        let before = pads.count
        pads.removeAll { pad in !there.contains { $0 === pad.controller } }
        // nobody lets go of the stick of a controller that is gone
        if pads.count < before { looking = .zero }
        thumbs = thumbs.filter { id, _ in there.contains { ObjectIdentifier($0) == id } }
        for controller in there {
            #if DEBUG
            Diary.write("controller \(controller.vendorName ?? "-"), \(controller.productCategory), extended \(controller.extendedGamepad != nil), micro \(controller.microGamepad != nil), attached \(controller.isAttachedToDevice), kind \(controller.microGamepad.map { String(describing: type(of: $0)) } ?? "-"), dpads \(controller.physicalInputProfile.dpads.keys.sorted()), buttons \(controller.physicalInputProfile.buttons.keys.sorted())")
            #endif
            controller.handlerQueue = .main
            if let pad = controller.extendedGamepad {
                let id = ObjectIdentifier(controller)
                guard number(id) == nil else { continue }
                let engine = controller.haptics?.createEngine(withLocality: .default)
                try? engine?.start()
                pads.append(Pad(controller: controller, engine: engine))
                pad.dpad.valueChangedHandler = { [weak self] _, x, y in MainActor.assumeIsolated { self?.press(\.cross, x, y, id) } }
                pad.leftThumbstick.valueChangedHandler = { [weak self] _, x, y in MainActor.assumeIsolated { self?.steer(x, y, id) } }
                pad.rightThumbstick.valueChangedHandler = { [weak self] _, x, y in
                    MainActor.assumeIsolated { self?.looking = SIMD2(abs(x) < 0.25 ? 0 : x, abs(y) < 0.25 ? 0 : y) }
                }
                for (button, what) in [(pad.buttonA, Press.select), (pad.buttonB, .back), (pad.buttonX, nil), (pad.buttonY, nil)] {
                    round(button, what, of: pad, id)
                }
                on(pad.buttonMenu, [.menu], id)
                // one turn, and with the finger behind it two: around, and back beside its own way
                on(pad.leftShoulder, [.turnLeft], id)
                on(pad.rightShoulder, [.turnRight], id)
                pull(pad.leftTrigger, .turnLeft, id)
                pull(pad.rightTrigger, .turnRight, id)
            } else if let pad = controller.microGamepad {
                // Since 2021 there is a ring around the pad with a button at each side, and only that one steers: thumbs mostly
                // press it, and touch the pad on the way there without meaning it. On the older remote they swipe.
                let id = ObjectIdentifier(controller), ring = controller.physicalInputProfile.dpads[GCInputDirectionalCardinalDpad], hasRing = ring != nil
                ring?.valueChangedHandler = { [weak self] _, x, y in
                    MainActor.assumeIsolated { self?.remote(id, "ring \(x) \(y)") { $0.ring(x, y, at: $1, heading: $2) } }
                }
                // it says where the thumb is, from -1 to 1, and nothing but zeros when there is none
                pad.reportsAbsoluteDpadValues = true
                pad.dpad.valueChangedHandler = { [weak self] _, x, y in
                    MainActor.assumeIsolated {
                        self?.remote(id, "pad \(x) \(y)", steers: !hasRing) { $0.move(to: SIMD2(x, y), at: $1, heading: $2) }
                    }
                }
                pad.buttonA.pressedChangedHandler = { [weak self, weak pad] _, _, isPressed in
                    MainActor.assumeIsolated {
                        self?.pressed = .now
                        if isPressed { self?.center(true) }
                        var isCenter = false
                        self?.remote(id, "press \(isPressed)") { thumb, time, heading in
                            isCenter = thumb.press(isPressed)
                            // the older remote only has one button below the whole pad, and in the menus all of it chooses
                            guard !hasRing, let place = pad?.dpad else { return nil }
                            isCenter = !isPressed
                            let x = place.xAxis.value, y = place.yAxis.value, isAtEdge = isPressed && max(abs(x), abs(y)) > 0.5
                            guard isAtEdge else { return thumb.ring(0, 0, at: time) }
                            return thumb.ring(abs(x) > abs(y) ? x : 0, abs(x) > abs(y) ? 0 : y, at: time, heading: heading)
                        }
                        if isCenter { self?.center(false) }
                    }
                }
            }
        }
        for (i, pad) in pads.enumerated() { pad.controller.playerIndex = GCControllerPlayerIndex(rawValue: i) ?? .indexUnset }
    }

    /// Something has happened on this remote.
    private func remote(_ id: ObjectIdentifier, _ what: @autoclosure () -> String, steers: Bool = true, _ say: (inout Thumb, Double, Direction?) -> Direction?) {
        touched = .now
        let direction = say(&thumbs[id, default: Thumb()], CACurrentMediaTime(), heading(.remote))
        #if DEBUG
        Diary.write("\(what())\(direction.map { " -> \($0)" } ?? "")")
        #endif
        guard let direction else { return }
        if steers { press(Press(direction), .remote) } else { swiped() }
    }

    private func number(_ id: ObjectIdentifier) -> Int? { pads.firstIndex { ObjectIdentifier($0.controller) == id } }

    private func on(_ button: GCControllerButtonInput, _ what: [Press], _ id: ObjectIdentifier) {
        button.pressedChangedHandler = { [weak self] _, _, isPressed in
            guard isPressed else { return }
            MainActor.assumeIsolated { self?.say(what, id) }
        }
    }

    /// Fingers rest on the triggers, and the system takes the slightest touch for a press. So one has to go halfway in, and most of the
    /// way back before it counts again.
    private func pull(_ trigger: GCControllerButtonInput, _ turn: Press, _ id: ObjectIdentifier) {
        trigger.valueChangedHandler = { [weak self] _, value, _ in
            MainActor.assumeIsolated {
                guard let self, let number = self.number(id) else { return }
                if value < 0.25 { self.pads[number].pulled.remove(turn) }
                if value >= 0.5, self.pads[number].pulled.insert(turn).inserted { self.say([turn, turn], id) }
            }
        }
    }

    private func say(_ what: [Press], _ id: ObjectIdentifier) {
        guard let number = number(id) else { return }
        #if DEBUG
        Diary.write("pad \(number) \(what)")
        #endif
        last = id
        for press in what { self.press(press, .pad(number)) }
    }

    /// A, B, X and Y lie like the sides of a cross. In a maze they steer, and in the menus they say `what`.
    private func round(_ button: GCControllerButtonInput, _ what: Press?, of pad: GCExtendedGamepad, _ id: ObjectIdentifier) {
        button.pressedChangedHandler = { [weak self, weak pad] _, _, isPressed in
            MainActor.assumeIsolated {
                guard let self, let pad else { return }
                func side(_ less: GCControllerButtonInput, _ more: GCControllerButtonInput) -> Float {
                    (more.isPressed ? 1 : 0) - (less.isPressed ? 1 : 0)
                }
                let isSteering = self.isSteering()
                if isSteering { self.steered = .now }
                // they are followed in the menus too: one that is still down when the maze begins has not been pressed there
                self.press(\.buttons, side(pad.buttonX, pad.buttonB), side(pad.buttonA, pad.buttonY), id, counts: isSteering)
                if !isSteering, isPressed, let what { self.say([what], id) }
            }
        }
    }

    private func press(_ which: WritableKeyPath<Pad, Cross>, _ x: Float, _ y: Float, _ id: ObjectIdentifier, counts: Bool = true) {
        guard let number = number(id) else { return }
        touched = .now
        last = id
        let direction = pads[number][keyPath: which].press(x, y, at: CACurrentMediaTime(), heading: heading(.pad(number)))
        #if DEBUG
        Diary.write("cross \(number) \(x) \(y)\(direction.map { " -> \($0)" } ?? "")")
        #endif
        if counts, let direction { press(Press(direction), .pad(number)) }
    }

    /// A stick has to go halfway to one side, and most of the way back before that side counts again.
    private func steer(_ x: Float, _ y: Float, _ id: ObjectIdentifier) {
        guard let number = number(id) else { return }
        #if DEBUG
        Diary.write("stick \(number) \(x) \(y)")
        #endif
        touched = .now
        last = id
        let far = max(abs(x), abs(y))
        if far < 0.33 { pads[number].stick = nil }
        guard far >= 0.5, max(abs(x), abs(y)) > 1.25 * min(abs(x), abs(y)) else { return }
        let direction: Direction = abs(x) > abs(y) ? (x > 0 ? .right : .left) : (y > 0 ? .up : .down)
        guard direction != pads[number].stick else { return }
        pads[number].stick = direction
        press(Press(direction), .pad(number))
    }

    /// When two play, each of them sees on the controller which snake it is.
    func light(_ seats: Seats) {
        for player in 0..<2 {
            guard let number = seats.pad(of: player), number < pads.count else { continue }
            pads[number].controller.light?.color = player == 0 ? GCColor(red: 0.1, green: 1, blue: 0.1) : GCColor(red: 0.05, green: 0.2, blue: 1)
        }
    }

    /// Shakes the controller, or the telephone.
    func rumble(_ strength: Float, sharp: Float, seconds: Double) {
        if let pad = pads.first(where: { ObjectIdentifier($0.controller) == last }) ?? pads.last {
            return shake(pad.engine, strength, sharp: sharp, seconds: seconds)
        }
        #if os(iOS)
        if engine == nil && CHHapticEngine.capabilitiesForHardware().supportsHaptics {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
        }
        #endif
        shake(engine, strength, sharp: sharp, seconds: seconds)
    }

    /// Only this controller
    func rumble(_ strength: Float, sharp: Float, seconds: Double, pad number: Int?) {
        if let number, number < pads.count { shake(pads[number].engine, strength, sharp: sharp, seconds: seconds) }
    }

    private func shake(_ engine: CHHapticEngine?, _ strength: Float, sharp: Float, seconds: Double) {
        guard let engine else { return }
        let event = CHHapticEvent(
            eventType: seconds < 0.1 ? .hapticTransient : .hapticContinuous,
            parameters: [.init(parameterID: .hapticIntensity, value: strength), .init(parameterID: .hapticSharpness, value: sharp)],
            relativeTime: 0, duration: seconds)
        guard let pattern = try? CHHapticPattern(events: [event], parameters: []), (try? engine.start()) != nil else { return }
        try? engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
    }
}
