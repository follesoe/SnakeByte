import Foundation

/// The keys of a whole game, and the time on the clock when it began: the apples are at the same places every time.
public struct Recording: Sendable {
    public let name: String
    public let minute: Int, second: Int
    /// What was typed each time that the game asked
    public private(set) var keys: [Key?] = []
    /// What the original's screen and memory were like at each pause, as one number
    public private(set) var pauses: [UInt32] = []

    /// A row with the time, and then a key and a pause in each.
    public init?(_ file: URL) {
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        let rows = text.split(separator: "\n"), time = rows.first?.split(separator: " ").compactMap { Int($0) } ?? []
        guard time.count == 2 else { return nil }
        name = file.deletingPathExtension().lastPathComponent
        (minute, second) = (time[0], time[1])
        for row in rows.dropFirst() {
            let parts = row.split(separator: " ")
            if let key = Int(parts[0]) { keys.append(Key(rawValue: key)) }
            if parts.count > 1, let pause = UInt32(parts[1], radix: 16) { pauses.append(pause) }
        }
    }
}
