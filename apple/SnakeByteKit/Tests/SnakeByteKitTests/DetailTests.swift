import Testing
@testable import SnakeByteKit

@Suite struct DetailTests {
    @Test("The older Apple TV draws fewer points than the television has, and more where there is more time")
    func older() {
        let slow = Detail(speed: 1, beat: 1 / 50.0), quick = Detail(speed: 1, beat: 1 / 60.0)
        #expect(slow.lines == 900)
        #expect(quick.lines == 720)
        #expect(slow.hasShadows && quick.hasShadows)
    }

    @Test("In the dark and with two mazes it leaves out the shadows before the picture gets coarse", arguments: [(true, false), (false, true), (true, true)])
    func withoutShadows(isDark: Bool, hasHalves: Bool) {
        for beat in [1 / 50.0, 1 / 60.0] {
            let detail = Detail(speed: 1, beat: beat, isDark: isDark, hasHalves: hasHalves)
            #expect(!detail.hasShadows)
            #expect(detail.lines >= 720)
        }
    }

    @Test("The Apple TV of the fourth generation draws every maze with 1800 lines and shadows, and can still be woken up")
    func newest() {
        for (isDark, hasHalves) in [(false, false), (true, false), (false, true)] {
            let detail = Detail(speed: 3.8, beat: 1 / 50.0, isDark: isDark, hasHalves: hasHalves)
            #expect(detail.lines == 1800 && detail.hasShadows)
            #expect(detail.finer(by: 3).lines == 2160)
        }
        #expect(Detail(speed: 3.8, beat: 1 / 60.0).lines == 1800)
    }

    @Test("A quicker chip never draws less, and a quick one nearly everything")
    func quicker() {
        for (isDark, hasHalves) in [(false, false), (true, false), (false, true)] {
            var before = 0
            for speed in stride(from: 0.5, through: 8, by: 0.25) {
                let detail = Detail(speed: speed, beat: 1 / 60.0, isDark: isDark, hasHalves: hasHalves)
                // the step at which the shadows come takes some lines
                if detail.hasShadows == Detail(speed: speed - 0.25, beat: 1 / 60.0, isDark: isDark, hasHalves: hasHalves).hasShadows { #expect(detail.lines >= before) }
                before = detail.lines
            }
            #expect(before == 1800)
        }
    }

    @Test("When it was too slow it goes down, but not for ever")
    func slower() {
        let lines = (0..<20).map { Detail(speed: 1, beat: 1 / 50.0, slower: $0).lines }
        #expect(lines[1] < lines[0])
        #expect(lines.last == Detail.steps.last)
    }

    @Test("A screen with fewer points than planned is drawn as it is")
    func share() {
        let detail = Detail(speed: 1, beat: 1 / 50.0)
        #expect(detail.share(of: 2160) == 900 / 2160.0)
        #expect(detail.share(of: 720) == 1)
        #expect(detail.share(of: 0) == 1)
    }

    /// What it says to pictures that take this many beats, and when
    private func advice(_ pulse: inout Pulse, for seconds: Double, beats: (Int) -> Double) -> [(at: Int, Pulse.Advice)] {
        var time = 0.0, all: [(at: Int, Pulse.Advice)] = [], number = 0
        while time < seconds {
            let gap = beats(number) * pulse.beat
            time += gap
            number += 1
            if let advice = pulse.picture(after: gap) { all.append((Int(time.rounded()), advice)) }
        }
        return all
    }

    @Test("When every second beat is missed it wakes the chip, and draws less only when that does not help")
    func pulse() {
        var pulse = Pulse(beat: 1 / 50.0)
        let said = advice(&pulse, for: 8.5) { _ in 2 }
        #expect(said.map(\.1) == [.wake, .wake, .wake, .less, .wake, .wake, .wake, .less])
        #expect(said.map(\.at) == Array(1...8))
    }

    @Test("A few late pictures are nothing")
    func fewLate() {
        var pulse = Pulse(beat: 1 / 60.0)
        #expect(advice(&pulse, for: 30) { $0 % 10 == 0 ? 3 : 1 }.isEmpty)
    }

    @Test("Slow for a second now and then never makes the picture coarser")
    func nowAndThen() {
        var pulse = Pulse(beat: 1 / 50.0), all: [Pulse.Advice] = []
        for _ in 0..<20 {
            all += advice(&pulse, for: 1) { _ in 2 }.map(\.1)
            all += advice(&pulse, for: 12) { _ in 1 }.map(\.1)
        }
        #expect(!all.isEmpty)
        #expect(all.allSatisfy { $0 == .wake })
    }

    @Test("What came before a curtain does not count after it")
    func rest() {
        var pulse = Pulse(beat: 1 / 50.0)
        for _ in 0..<10 {
            #expect(advice(&pulse, for: 0.9) { _ in 2 }.isEmpty)
            pulse.rest()
        }
    }
}
