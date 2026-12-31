/// The best apple eaters.
public struct HighScores: Shared {
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public var id: Int
        public var name: String
        public var score: Int
        public var seconds: Int

        init(id: Int, name: String, score: Int, seconds: Int) {
            self.id = id
            self.name = name
            self.score = score
            self.seconds = seconds
        }

        public init(from decoder: any Decoder) throws {
            let file = try decoder.container(keyedBy: CodingKeys.self)
            name = try file.decode(String.self, forKey: .name)
            score = try file.decode(Int.self, forKey: .score)
            seconds = try file.decode(Int.self, forKey: .seconds)
            id = try file.decode(Int.self, forKey: .id)
            // the first lists counted 1, 2, 3, and so would every device
            if id < Entry.firstID { id = Entry.firstID - 1 - score * 100_000 - seconds }
        }

        static let firstID = 1 << 40
    }

    public static let places = 8
    public static let longestName = 12

    public private(set) var entries: [Entry] = []

    public init() {}

    public var best: Int { entries.first?.score ?? 0 }

    /// Makes room for this result, which has no name yet. Returns which one it is, or nil if it is not good enough.
    public mutating func enter(score: Int, seconds: Int) -> Entry.ID? {
        let place = entries.firstIndex { score >= $0.score } ?? entries.count
        guard score > 0, place < HighScores.places else { return nil }
        let entry = Entry(id: .random(in: Entry.firstID..<1 << 52), name: "", score: score, seconds: seconds)
        entries.insert(entry, at: place)
        entries.removeLast(max(0, entries.count - HighScores.places))
        return entry.id
    }

    /// Returns the name as it is in the list.
    @discardableResult public mutating func name(_ id: Entry.ID, _ name: String) -> String {
        let words = name.split(whereSeparator: \.isWhitespace).joined(separator: " "), name = String(words.prefix(HighScores.longestName))
        if let i = entries.firstIndex(where: { $0.id == id }) { entries[i].name = name }
        return name
    }

    public func rank(_ id: Entry.ID) -> Int? {
        entries.firstIndex { $0.id == id }.map { $0 + 1 }
    }

    /// The best of both lists
    public func merged(with other: HighScores) -> HighScores {
        var all = entries
        for entry in other.entries {
            if let i = all.firstIndex(where: { $0.id == entry.id }) {
                if all[i].name.isEmpty { all[i].name = entry.name }
            } else {
                all.append(entry)
            }
        }
        var scores = HighScores()
        scores.entries = Array(all.sorted { ($0.score, $1.seconds, $0.id) > ($1.score, $0.seconds, $1.id) }.prefix(HighScores.places))
        return scores
    }
}
