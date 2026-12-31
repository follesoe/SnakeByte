/// One of the squares of a maze. The first one is 1, 1 in the upper left corner.
public struct Cell: Hashable, Codable, Sendable {
    public var x, y: Int

    public init(_ x: Int, _ y: Int) {
        self.x = x
        self.y = y
    }

    public func next(_ direction: Direction) -> Cell {
        Cell(x + direction.x, y + direction.y)
    }
}

public enum Direction: Int, CaseIterable, Codable, Sendable {
    case up, left, down, right

    public var x: Int { self == .left ? -1 : self == .right ? 1 : 0 }
    public var y: Int { self == .up ? -1 : self == .down ? 1 : 0 }
    public var opposite: Direction { turned(by: 2) }
    public var toLeft: Direction { turned(by: 1) }
    public var toRight: Direction { turned(by: 3) }

    private func turned(by quarters: Int) -> Direction {
        Direction(rawValue: (rawValue + quarters) & 3)!
    }
}

public enum Maze {
    public static let width = 30
    public static let height = 24
    public static let count = 30
    /// The column of the way in, below, and of the way out, above.
    public static let door = 16

    public static let entrance = Cell(door, height)
    public static let exit = Cell(door, 1)

    /// The original draws its mazes with these. `brick` is which of its bricks.
    enum Wall: Sendable {
        case across(row: Int, ClosedRange<Int>, brick: Int)
        case down(column: Int, ClosedRange<Int>, brick: Int)
        case brick(Cell, brick: Int)
        case gap(Cell)
    }

    /// Goes through all bricks of a maze in the order in which the original draws them; a gap has none.
    static func build(_ number: Int, put: (Cell, Int?) -> Void) {
        for wall in frame + all[number - 1] {
            switch wall {
            case .across(let row, let columns, let brick):
                for x in columns { put(Cell(x, row), brick) }
            case .down(let column, let rows, let brick):
                for y in rows { put(Cell(column, y), brick) }
            case .brick(let cell, let brick):
                put(cell, brick)
            case .gap(let cell):
                put(cell, nil)
            }
        }
    }

    /// The cells with a wall, without a game.
    public static func walls(_ number: Int) -> Set<Cell> {
        var cells: Set<Cell> = []
        build(number) { cell, brick in
            if brick == nil { cells.remove(cell) } else { cells.insert(cell) }
        }
        return cells
    }
}
