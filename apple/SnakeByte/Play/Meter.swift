#if DEBUG
import Foundation
import QuartzCore

/// How fast the pictures come on a real device, for `-meter YES`: every two seconds, a line for whoever started the app.
@MainActor final class Meter {
    static let shared = UserDefaults.standard.bool(forKey: "meter") ? Meter() : nil

    private let start = CACurrentMediaTime()
    private var last = 0.0, since = 0.0, gaps: [Double] = [], work: [Double] = []

    /// `place` is what is to be seen.
    func measure(_ place: @autoclosure () -> String, _ frame: () -> Void) {
        let begin = CACurrentMediaTime()
        frame()
        let end = CACurrentMediaTime()
        if last > 0 {
            gaps.append(begin - last)
            if begin - last > 0.15 { say("gap of \(ms(begin - last)) at \(ms(begin - start)), \(place())") }
        }
        work.append(end - begin)
        last = begin
        if since == 0 { since = begin }
        guard begin - since >= 2, !gaps.isEmpty else { return }
        let sorted = gaps.sorted(), busy = work.sorted()
        say(
            "\(String(format: "%.1f", Double(gaps.count) / (begin - since))) a second, gap \(ms(sorted[sorted.count / 2])) usual \(ms(sorted[sorted.count * 95 / 100])) bad \(ms(sorted.last!)) worst, own work \(ms(busy[busy.count / 2])) usual \(ms(busy.last!)) worst")
        (since, gaps, work) = (begin, [], [])
    }

    private func ms(_ seconds: Double) -> String { String(format: "%.1f", seconds * 1000) }

    func say(_ text: String) { fputs("meter: \(text)\n", stderr) }
}
#endif
