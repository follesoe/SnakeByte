/// A part of the first maze
public struct Meadow: Equatable, Sendable {
    public let columns: ClosedRange<Int>, rows: ClosedRange<Int>
    /// All of it, but for the cells along the wall
    public static let all = Meadow(columns: 2...Maze.width - 1, rows: 2...Maze.height - 1)

    public func contains(_ cell: Cell) -> Bool { columns ~= cell.x && rows ~= cell.y }

    /// How many steps it is to get there
    func way(from cell: Cell) -> Int {
        abs(cell.x - min(max(cell.x, columns.lowerBound), columns.upperBound)) + abs(cell.y - min(max(cell.y, rows.lowerBound), rows.upperBound))
    }
}

/// The snake on the title screen, which goes its own way through the first maze.
public struct Wanderer: Sendable {
    public struct Apple: Identifiable, Sendable {
        public let id: Int
        public let cell: Cell
        public let born: Float
        var place: Float?
    }

    static let step: Float = 0.15

    public private(set) var trail = Trail()
    public private(set) var apples: [Apple] = []
    public private(set) var seconds: Float = 0
    private var due: Float = 0
    private let walls = Maze.walls(1)
    private var nextID = 0
    private var meadow = Meadow.all
    private var dice: Dice

    /// It goes the same way after the same seed.
    public init(seed: UInt64 = .random(in: 0 ... .max)) {
        dice = Dice(seed: seed)
        for cell in [Cell(6, 16), Cell(23, 15), Cell(11, 12), Cell(26, 7), Cell(4, 8), Cell(19, 4)] { put(cell, born: -5) }
    }

    public mutating func frame(_ time: Float) {
        seconds += time
        while seconds >= due {
            due += Wanderer.step
            walk()
        }
        trail.move(1 - (due - seconds) / Wanderer.step)
        let nose = trail.nose
        apples.removeAll { $0.place.map { nose >= $0 + 0.12 } ?? false }
    }

    private mutating func put(_ cell: Cell, born: Float) {
        nextID += 1
        apples.append(Apple(id: nextID, cell: cell, born: born))
    }

    /// Where it goes from now on. When it has only just come, it is there at once.
    public mutating func stay(in meadow: Meadow) {
        guard meadow != self.meadow else { return }
        self.meadow = meadow
        for _ in 0..<10 where apples.count(where: { meadow.contains($0.cell) }) < 4 { putSomewhere(born: seconds - 5) }
        guard seconds < 1 else { return }
        var left = 60
        while left > 0, !(0...9).allSatisfy({ meadow.contains(trail.cell(trail.head - $0)) }) {
            walk()
            left -= 1
        }
    }

    private mutating func putSomewhere(born: Float) {
        // the snake turns before it comes to the edge, and would never get an apple there
        let columns = meadow.columns.lowerBound + 1...meadow.columns.upperBound - 1, rows = meadow.rows.lowerBound + 1...meadow.rows.upperBound - 1
        for _ in 0..<20 {
            let cell = Cell(.random(in: columns, using: &dice), .random(in: rows, using: &dice))
            if !walls.contains(cell), !apples.contains(where: { $0.cell == cell }), !(0...9).contains(where: { trail.cell(trail.head - $0) == cell }) {
                return put(cell, born: born)
            }
        }
    }

    /// Straight on as a rule, and never into a wall or itself.
    private mutating func walk() {
        let head = trail[trail.head], from = trail.head == 0 ? Direction.up : head.from
        let isHome = meadow.contains(head.cell)
        let free = { [walls, trail, meadow] (direction: Direction, far: Int) in
            var cell = head.cell
            for _ in 0..<far {
                cell = cell.next(direction)
                let inside = (isHome ? meadow : .all).contains(cell)
                if !inside || walls.contains(cell) || (1...9).contains(where: { trail.cell(trail.head - $0) == cell }) { return false }
            }
            return true
        }
        var to = from
        let sides = [from.toLeft, from.toRight].shuffled(using: &dice)
        if !isHome, let back = ([from] + sides).filter({ free($0, 1) }).min(by: { meadow.way(from: head.cell.next($0)) < meadow.way(from: head.cell.next($1)) }) {
            to = back
        } else if !free(from, 2) || Float.random(in: 0..<1, using: &dice) < 0.12 {
            if let side = sides.first(where: { free($0, 3) }) {
                to = side
            } else if !free(from, 1) {
                // when there is no way at all, it rather goes over itself than into a wall
                to = sides.first { free($0, 1) } ?? ([from] + sides).first { meadow.contains(head.cell.next($0)) } ?? from
            }
        }
        trail.advance(to)
        let head2 = trail.head
        trail.go(nose: Float(head2), tail: Float(head2 - 9))
        let cell = trail.cell(head2)
        if let i = apples.firstIndex(where: { $0.cell == cell && $0.place == nil }) {
            apples[i].place = Float(head2)
            putSomewhere(born: seconds)
        }
    }
}
