#if DEBUG
import Foundation
import SnakeByteKit

/// A whole climb that the pilot has made, always the same one, with a place to go on from in every second of it
@MainActor final class Journey {
    struct Mark {
        var climb: Climb, pilot: Pilot, now: Double
        /// How long it takes from here to the moment that was asked for
        var left = 0.0
    }

    private var marks: [Mark] = []
    /// When so many apples were eaten in a maze, the last time that the snake was there
    private var moments: [[Double]] = Array(repeating: Array(repeating: 0, count: 11), count: 31)

    /// Of all climbs in the first ten minutes of an hour, this is the one with the fewest accidents.
    init(minute: Int = 2, second: Int = 13) {
        var climb = Climb(minute: minute, second: second), pilot = Pilot(), frames = 0, before = (0, -1)
        while climb.phase != .onTheRoof, climb.phase != .over, frames < 200_000 {
            if frames % 60 == 0 { marks.append(Mark(climb: climb, pilot: pilot, now: Double(frames) / 60)) }
            frames += 1
            pilot.steer(&climb)
            climb.frame(now: Double(frames) / 60)
            _ = climb.takeNews()
            let game = climb.game, now = (game.maze, min(10, max(0, 10 - game.apples)))
            if now != before, climb.phase == .playing || climb.phase == .waiting {
                moments[now.0][now.1] = Double(frames) / 60
                before = now
            }
        }
    }

    func mark(maze: Int, eaten: Int, after: Double, before: Double) -> Mark? {
        let end = moments[maze][eaten] + after
        guard var mark = marks.last(where: { $0.now <= end - before }) else { return nil }
        mark.left = end - mark.now
        return mark
    }
}

extension Play {
    /// So much time passes, as if a screen had shown it. `fit` is for somebody else's picture, which may have changed by then.
    func pass(_ seconds: Double, _ fit: () -> Void = {}) async {
        fit()
        for i in 0..<max(1, Int((seconds * 60).rounded())) {
            frame(1 / 60)
            if i % 20 == 0 { try? await Task.sleep(for: .milliseconds(1)) }
            while isDark {
                frame(1 / 60)
                try? await Task.sleep(for: .milliseconds(4))
            }
        }
        fit()
        frame(1 / 600)
        stage.showTitle(false, seconds: 0)
    }

    /// Stands still in moments of a climb, such as `-moments 4/8/1.2,20/9/1.2/90`: in maze 4, 1.2 seconds after eight apples. With a fourth
    /// number there are so many pictures of a film, a thirtieth of a second apart. For each picture it puts the file "ready" into its
    /// folder for passing files, and goes on when that has been taken away. This is how tools/store/vision.sh gets its pictures of the
    /// simulator.
    func stand(in moments: String) async {
        let journey = Journey(), ready = URL.temporaryDirectory.appending(path: "ready")
        isPosed = true
        for moment in moments.split(separator: ",").map({ $0.split(separator: "/").compactMap { Double($0) } }) where moment.count > 2 {
            guard let mark = journey.mark(maze: Int(moment[0]), eaten: Int(moment[1]), after: moment[2], before: 3) else { continue }
            await pose(mark.climb, mark.pilot, at: mark.now)
            await pass(mark.left)
            for i in 0..<(moment.count > 3 ? Int(moment[3]) : 1) {
                if i > 0 { for _ in 0..<2 { frame(1 / 60) } }
                // until all of it is on the screen
                try? await Task.sleep(for: .seconds(i == 0 ? 1.5 : 0.1))
                try? Data().write(to: ready)
                while FileManager.default.fileExists(atPath: ready.path) { try? await Task.sleep(for: .milliseconds(5)) }
            }
        }
        isPosed = false
    }
}
#endif
