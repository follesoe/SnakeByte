import CoreHaptics
import Foundation

/// Shakes a controller or the telephone. It takes a tenth of a second and more until that can shake for the first time,
/// so all of it happens on a queue of its own, and no picture waits for it.
nonisolated final class Shaker: @unchecked Sendable {
    private let queue = DispatchQueue(label: "no.follesoe.snakesummit.shaker", qos: .userInteractive)
    /// Only the queue touches it.
    private var engine: CHHapticEngine?

    /// What shakes a controller
    init(_ engine: CHHapticEngine) {
        self.engine = engine
        queue.async { [self] in try? self.engine?.start() }
    }

    #if os(iOS)
    /// What shakes the telephone. It gets ready at once, so that the first shake is not late.
    init?() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return nil }
        queue.async { [self] in
            engine = try? CHHapticEngine()
            engine?.playsHapticsOnly = true
            engine?.isAutoShutdownEnabled = true
            try? engine?.start()
        }
    }
    #endif

    func shake(_ strength: Float, sharp: Float, seconds: Double) {
        queue.async { [self] in
            guard let engine else { return }
            let event = CHHapticEvent(
                eventType: seconds < 0.1 ? .hapticTransient : .hapticContinuous,
                parameters: [.init(parameterID: .hapticIntensity, value: strength), .init(parameterID: .hapticSharpness, value: sharp)],
                relativeTime: 0, duration: seconds)
            // it stops by itself after a while, and when the game is away
            guard let pattern = try? CHHapticPattern(events: [event], parameters: []), (try? engine.start()) != nil else { return }
            try? engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        }
    }
}
