#if os(tvOS) || os(iOS)
import Metal
import QuartzCore
import SnakeByteKit
import UIKit

/// With how many points this Apple TV, iPhone or iPad draws the world: as many as it has the time for.
@MainActor @Observable final class Drawing {
    private(set) var detail = Detail(speed: Drawing.speed, beat: 1 / 60)
    @ObservationIgnored private var pulse = Pulse(beat: 1 / 60)
    @ObservationIgnored private var kind: Kind?
    /// The one to go back to after so many pictures
    @ObservationIgnored private var usual = Detail(speed: Drawing.speed, beat: 1 / 60)
    @ObservationIgnored private var waking = 0
    @ObservationIgnored private var last = CACurrentMediaTime()
    /// How many points the screen has
    @ObservationIgnored var screen = Double.infinity {
        didSet { if screen != oldValue, let kind { choose(kind) } }
    }
    /// How many steps each kind of picture had to go down
    @ObservationIgnored private var slower: [Kind: Int] = [:]

    private struct Kind: Hashable {
        var isDark: Bool, hasHalves: Bool
    }

    /// How many steps it goes down at most. A phone can also be slow because it is hot or saves its battery, and the system then
    /// shows fewer pictures however coarse they are.
    #if os(tvOS)
    private static let most = Detail.steps.count
    #else
    private static let most = 3
    #endif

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
        guard counts, Drawing.isReal else { return pulse.rest() }
        if waking > 0 {
            waking -= 1
            if waking == 0 { detail = usual }
            return pulse.rest()
        }
        guard let advice = pulse.picture(after: gap), let kind else { return }
        if advice == .less, slower[kind, default: 0] < Drawing.most {
            slower[kind, default: 0] += 1
            choose(kind)
        }
        #if os(tvOS)
        // more work for a moment, so that the chip runs faster again. A phone would only get hot.
        waking = 10
        detail = usual.finer(by: 3)
        #endif
        #if DEBUG
        Meter.shared?.say("\(advice)")
        #endif
    }

    private func choose(_ kind: Kind) {
        // the television is only known once there is something on it
        let beat = Drawing.beat, speed = Drawing.speed
        pulse = Pulse(beat: beat)
        var new = Detail(speed: speed, beat: beat, isDark: kind.isDark, hasHalves: kind.hasHalves, screen: screen, slower: slower[kind] ?? 0)
        #if DEBUG
        if let speed = UserDefaults.standard.string(forKey: "speed").flatMap(Double.init) {
            new = Detail(speed: speed, beat: beat, isDark: kind.isDark, hasHalves: kind.hasHalves, screen: screen)
        }
        Meter.shared?.say("\(new.lines) lines, \(Int(new.share(of: screen) * 100)) percent of \(Int(screen)) points, shadows \(new.hasShadows), beat \(beat), speed \(speed), kind \(kind)")
        #endif
        usual = new
        waking = 0
        if new != detail { detail = new }
    }

    /// Of the graphics chip, where 1 is the A12 of an Apple TV 4K of 2021. That one and the A19 of the fourth generation
    /// (apple10) are measured, and the others are taken a little lower than they are said to be. The chips of an iPad with an M in
    /// their name have at least twice as many cores.
    private static let speed: Double = {
        guard isReal else { return 100 }
        guard let chip = MTLCreateSystemDefaultDevice() else { return 1 }
        let speeds: [(MTLGPUFamily, Double)] = [(.apple10, 3.8), (.apple9, 2.8), (.apple8, 1.9), (.apple7, 1.6), (.apple6, 1.3), (.apple5, 1), (.apple4, 0.7)]
        let speed = speeds.first { chip.supportsFamily($0.0) }?.1 ?? 0.5
        return chip.name.contains(/\bM\d/) ? 2.2 * speed : speed
    }()

    /// A simulator draws with the chip of the Mac, and its speed says nothing.
    private static let isReal: Bool = {
        #if targetEnvironment(simulator)
        false
        #else
        true
        #endif
    }()

    /// Seconds between two pictures of the television, which has 50 or 60 of them. A phone may show more, and 60 are enough for it.
    private static var beat: Double {
        #if os(iOS)
        return 1 / 60
        #else
        let screens = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen }
        return 1 / Double(max(50, min(60, screens.first?.maximumFramesPerSecond ?? 60)))
        #endif
    }
}
#endif
