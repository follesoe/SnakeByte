import Foundation

/// Scores that Game Center does not have yet, because there was no network or nobody was signed in. They stay on this device until it
/// has them.
public struct Unsent: Codable, Equatable, Sendable {
    public struct Score: Codable, Equatable, Sendable {
        public let points: Int, date: Date
        /// Who was signed in, or nil when nobody was
        fileprivate(set) var player: String?

        /// The leaderboard of the week begins anew every Monday at midnight, UTC. A score from before that is not for this week.
        public func isOfThisWeek(at now: Date) -> Bool { Unsent.weeks.dateInterval(of: .weekOfYear, for: now)?.contains(date) ?? false }
    }

    private static let weeks: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }()

    private var scores: [Score] = []

    public init() {}

    public func scores(of player: String) -> [Score] { scores.filter { $0.player == player } }

    /// Of each player only two matter: the best one, and the best one of this week.
    public mutating func add(_ points: Int, of player: String?, at now: Date) {
        let theirs = scores.filter { $0.player == player } + [Score(points: points, date: now, player: player)]
        let best = [theirs, theirs.filter { $0.isOfThisWeek(at: now) }].compactMap { $0.max { $0.points < $1.points } }
        scores.removeAll { $0.player == player }
        for score in best where !scores.contains(score) { scores.append(score) }
    }

    /// Whoever signs in first has played the games before that.
    public mutating func belong(to player: String) {
        for i in scores.indices where scores[i].player == nil { scores[i].player = player }
    }

    public mutating func remove(_ score: Score) { scores.removeAll { $0 == score } }
}
