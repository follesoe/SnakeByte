/// A maze with everything that is in it right now
protocol Field {
    subscript(cell: Cell) -> Game.Content { get }
}

extension Game: Field {}
extension Arena: Field {}

/// How many steps it is to each cell that can be reached from one of them
struct Distances {
    fileprivate(set) var cells = 0
    private var steps = [Int](repeating: .max, count: (Maze.width + 2) * (Maze.height + 2))

    fileprivate(set) subscript(cell: Cell) -> Int {
        get { steps[cell.y * (Maze.width + 2) + cell.x] }
        set { steps[cell.y * (Maze.width + 2) + cell.x] = newValue }
    }
}

extension Field {
    func distances(from start: Cell) -> Distances {
        var far = Distances(), next = [start], i = 0
        far[start] = 0
        while i < next.count {
            let cell = next[i]
            i += 1
            for side in Direction.allCases {
                let to = cell.next(side)
                guard 1...Maze.width ~= to.x, 1...Maze.height ~= to.y, far[to] == .max, self[to] != .deadly else { continue }
                far[to] = far[cell] + 1
                next.append(to)
            }
        }
        far.cells = next.count
        return far
    }
}
