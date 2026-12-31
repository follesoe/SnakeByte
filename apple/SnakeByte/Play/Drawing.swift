#if os(tvOS)
import Metal
import QuartzCore
import SnakeByteKit
import UIKit

/// With how many points this Apple TV draws the world: as many as it has the time for.
@MainActor @Observable final class Drawing {
    private(set) var detail = Detail(speed: Drawing.speed, beat: 1 / 60)
    @ObservationIgnored private var pulse = Pulse(beat: 1 / 60)
    @ObservationIgnored private var kind: Kind?
    /// The one to go back to after so many pictures
    @ObservationIgnored private var usual = Detail(speed: Drawing.speed, beat: 1 / 60)
    @ObservationIgnored private var waking = 0
    @ObservationIgnored private var last = CACurrentMediaTime()
    /// How many steps each kind of picture had to go down
    @ObservationIgnored private var slower: [Kind: Int] = [:]

    private struct Kind: Hashable {
        var isDark: Bool, hasHalves: Bool
    }

    /// Before a world comes that has more or fewer lamps, or another player
    func prepare(hasHalves: Bool, isDark: Bool) {
        // one half can be in the dark while the other one is not
        let kind = Kind(isDark: isDark && !hasHalves, hasHalves: hasHalves)
        guard kind != self.kind else { return }
        self.kind = kind
        choose(kind)
    }

    /// The next picture has come. While a maze is built, the time does not count.
    func picture(counts: Bool) {
        let time = CACurrentMediaTime(), gap = time - last
        last = time
        guard counts else { return pulse.rest() }
        if waking > 0 {
            waking -= 1
            if waking == 0 { detail = usual }
            return pulse.rest()
        }
        guard let advice = pulse.picture(after: gap), let kind else { return }
        if advice == .less {
            slower[kind, default: 0] += 1
            choose(kind)
        }
        // more work for a moment, so that the chip runs faster again
        waking = 10
        detail = usual.finer(by: 3)
        #if DEBUG
        Meter.shared?.say("\(advice)")
        #endif
    }

    private func choose(_ kind: Kind) {
        // the television is only known once there is something on it
        let beat = Drawing.beat, speed = Drawing.speed
        pulse = Pulse(beat: beat)
        var new = Detail(speed: speed, beat: beat, isDark: kind.isDark, hasHalves: kind.hasHalves, slower: slower[kind] ?? 0)
        #if DEBUG
        if let speed = UserDefaults.standard.string(forKey: "speed").flatMap(Double.init) {
            new = Detail(speed: speed, beat: beat, isDark: kind.isDark, hasHalves: kind.hasHalves)
        }
        Meter.shared?.say("\(new.lines) lines, shadows \(new.hasShadows), beat \(beat), speed \(speed), kind \(kind)")
        #endif
        usual = new
        waking = 0
        if new != detail { detail = new }
    }

    /// Of the graphics chip, where 1 is the A12 of an Apple TV 4K of 2021. That one and the A19 of the fourth generation
    /// (apple10) are measured, and the others are taken a little lower than they are said to be.
    private static let speed: Double = {
        guard let chip = MTLCreateSystemDefaultDevice() else { return 1 }
        let speeds: [(MTLGPUFamily, Double)] = [(.apple10, 3.8), (.apple9, 2.8), (.apple8, 1.9), (.apple7, 1.6), (.apple6, 1.3), (.apple5, 1), (.apple4, 0.7)]
        return speeds.first { chip.supportsFamily($0.0) }?.1 ?? 0.5
    }()

    /// Seconds between two pictures of the television, which has 50 or 60 of them
    private static var beat: Double {
        let screens = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }
        return 1 / Double(max(50, min(60, screens.first?.maximumFramesPerSecond ?? 60)))
    }
}
#endif
