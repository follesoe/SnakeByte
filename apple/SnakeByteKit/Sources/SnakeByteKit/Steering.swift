/// A snake that can be steered.
protocol Steered {
    var direction: Direction { get }
    /// The next step with this key ends in a wall, or in a snake.
    func crashes(after key: Key?) -> Bool
}

extension Game: Steered {}

/// The turns that a player has asked for, and that the snake has not made yet.
///
/// Whatever the player does is typed, as on the original's keyboard, and the rules take one key for each step. But it is a little
/// kinder than that keyboard was: a turn that comes too early waits for an opening, and in front of a wall the snake stops for a
/// moment, for a turn that comes too late.
struct Steering: Sendable {
    /// For so many cells a turn waits.
    static let patience = 3
    /// For so many steps the snake stops.
    static let grace = 2.0
    /// In seconds, in the first maze. What takes longer is no step.
    static let longestStep = 0.14
    static let typedAhead = 4

    struct Typed: Sendable {
        let key: Key
        var waited = 0
    }

    private(set) var typed: [Typed] = []

    var first: Key? { typed.first?.key }

    mutating func clear() { typed.removeAll() }

    /// Nothing else counts any more.
    mutating func insist(on key: Key) { typed = [Typed(key: key)] }

    /// For the step that is taken now
    mutating func take() -> Key? { typed.isEmpty ? nil : typed.removeFirst().key }

    mutating func type(_ key: Key, for snake: some Steered, isCrawling: Bool = true) {
        if key.steers {
            // while a turn waits for an opening, the player can think better of it. To the same side again is the next turn when it was
            // a button for turning, and otherwise only an impatient thumb. A trigger types two of those turns at once.
            if waits(snake), typed.count == 1 || typed.allSatisfy({ $0.key == typed[0].key && $0.key.direction == nil }) {
                let old = typed[0].key.steers(snake.direction), way = key.direction ?? key.steers(snake.direction)
                if way == old.opposite || way == old && key.direction != nil { clear() }
            }
            // a thumb that stays on one side does not fill the queue
            let last = typed.reduce(snake.direction) { $1.key.steers($0) }
            if key.steers(last) == last && isCrawling { return }
        }
        guard typed.count < Steering.typedAhead else { return }
        typed.append(Typed(key: key))
    }

    /// Where the snake goes after all that was typed. A turn that waits for an opening does not count yet.
    func heading(_ snake: some Steered) -> Direction {
        waits(snake) ? snake.direction : typed.reduce(snake.direction) { $1.key.steers($0) }
    }

    /// The next turn came too early: there is a wall where it wants to go.
    func waits(_ snake: some Steered) -> Bool {
        guard let key = first, key.steers(snake.direction) != snake.direction else { return false }
        return snake.crashes(after: key)
    }

    /// The step is over and the opening has not come yet.
    mutating func waitLonger(_ snake: some Steered) {
        typed[0].waited += 1
        guard typed[0].waited > Steering.patience else { return }
        typed.removeFirst()
        // what came after it has lost its sense, and so has another turn to its own left or right, which was meant from there
        while let next = typed.first, next.key.steers, next.key.direction == nil || next.key.steers(snake.direction) == snake.direction { typed.removeFirst() }
    }

    /// The snake stands in front of a wall, or of a snake, and a turn can still save it. Its step was over at `due`.
    func hesitates(_ snake: some Steered, at now: Double, due: Double, step: Double) -> Bool {
        guard typed.isEmpty || waits(snake), snake.crashes(after: nil) else { return false }
        guard !snake.crashes(after: .turnLeft) || !snake.crashes(after: .turnRight) else { return false }
        return now < due + Steering.grace * min(step, Steering.longestStep)
    }
}
