import Foundation

/// Where a press comes from
enum Source: Hashable {
    /// The arrow keys, and all other keys that steer
    case arrows, letters
    case touch
    /// The remote of the Apple TV
    case remote
    /// Game controllers, in the order in which they came
    case pad(Int)
}

/// Who steers with what, when two play.
struct Seats: Equatable {
    /// How many game controllers there are
    var pads = 0
    var hasKeys = Seats.hasKeys, hasRemote = Seats.hasRemote

    /// Two on one keyboard only makes sense where everybody has one.
    static var hasKeys: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    static var hasRemote: Bool {
        #if os(tvOS)
        true
        #else
        false
        #endif
    }

    /// The number of the player, or none. With a controller for each, they are green and blue as they came. A single one is blue,
    /// and green has the keyboard or the remote.
    func player(_ source: Source) -> Int? {
        switch source {
        case .touch: nil
        case .pad(let number): pads > 1 ? (number < 2 ? number : nil) : hasKeys || hasRemote ? 1 : 0
        case .arrows: 0
        case .letters: pads == 1 && hasKeys ? 0 : 1
        case .remote: pads > 1 ? nil : 0
        }
    }

    /// Which controller this player has
    func pad(of player: Int) -> Int? { (0..<min(pads, 2)).first { self.player(.pad($0)) == player } }

    /// What this player steers with, if there is something
    func words(_ player: Int) -> Words? {
        if pads > 1 { return .said("Controller \(player + 1)") }
        if hasKeys { return pads == 1 ? [.said("Keyboard"), .said("Controller")][player] : [.said("Arrow keys"), .asItIs("W A S D")][player] }
        if hasRemote { return player == 0 ? .said("Remote") : pads == 1 ? .said("Controller") : nil }
        return player == 0 && pads == 1 ? .said("Controller") : nil
    }

    var isReady: Bool { words(0) != nil && words(1) != nil }
}
