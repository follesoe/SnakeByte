import Foundation

/// Something that is kept on more than one device. Both sides may have changed since they last met.
public protocol Shared: Codable, Equatable, Sendable {
    /// What both of them know. It does not matter who asks whom, nor how often.
    func merged(with other: Self) -> Self
}

/// The climbs that are not over yet. Each of them stands for itself, so that a new game on one device never costs the progress of
/// another one.
public struct SavedClimbs: Shared {
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public var date: Date
        public var maze: Int, stage: Int, score: Int
        /// Seconds that were played. The clocks of two devices may differ, but this only grows.
        public var played: Double
        /// The climb itself, or nil when it is over. That is worth remembering, or another device would bring it back.
        public var file: Data?
    }

    /// Older ones make room for new ones.
    public static let places = 3
    static let remembered = 24

    private var entries: [Entry] = []

    public init() {}

    /// Those that can go on, the last one first
    public var open: [Entry] { entries.filter { $0.file != nil } }

    public func entry(_ id: UUID) -> Entry? { entries.first { $0.id == id } }

    /// Keeps a climb as it is now. Once it is over, on whichever device, it stays over.
    public mutating func keep(_ id: UUID, _ climb: Climb, date: Date) {
        guard let stopped = climb.stopped, let file = stopped.file else { return }
        let game = stopped.game
        self = merged(with: [Entry(id: id, date: date, maze: game.maze, stage: game.stage, score: game.score, played: stopped.played, file: file)])
    }

    public mutating func end(_ id: UUID, _ climb: Climb, date: Date) {
        self = merged(with: [Entry(id: id, date: date, maze: climb.game.maze, stage: climb.game.stage, score: climb.game.score, played: climb.played, file: nil)])
    }

    public func merged(with other: SavedClimbs) -> SavedClimbs { merged(with: other.entries) }

    private func merged(with others: [Entry]) -> SavedClimbs {
        var all: [UUID: Entry] = [:]
        for entry in entries + others {
            guard let known = all[entry.id] else {
                all[entry.id] = entry
                continue
            }
            if known.file == nil && entry.file != nil { continue }
            // the one that went further
            if known.file != nil && entry.file == nil || (entry.played, entry.date) > (known.played, known.date) { all[entry.id] = entry }
        }
        let sorted = all.values.sorted(by: SavedClimbs.isLater)
        var climbs = SavedClimbs()
        climbs.entries = Array(sorted.filter { $0.file != nil }.prefix(SavedClimbs.places)) + Array(sorted.filter { $0.file == nil }.prefix(SavedClimbs.remembered))
        return climbs
    }

    /// Two devices have to agree on it, also when it is the same moment.
    private static func isLater(_ a: Entry, _ b: Entry) -> Bool {
        (a.date, a.score, a.id.uuidString) > (b.date, b.score, b.id.uuidString)
    }
}
