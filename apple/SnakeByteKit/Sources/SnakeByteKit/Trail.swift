import Foundation
import simd

/// Where the middle of a cell is in the world: x goes to the right, y up and z towards the player. The maze is around 0.
public enum World {
    /// From one maze up to the next.
    public static let rise: Float = 3
    /// Cells from the exit of one maze to the entrance of the next.
    public static let stairs: Float = 3
    /// How far the next maze is behind this one.
    public static let next = Float(Maze.height) + stairs

    public static func x(_ column: Float) -> Float { column - 15.5 }
    public static func z(_ row: Float) -> Float { row - 12.5 }
    public static func middle(_ cell: Cell) -> Vector { Vector(x(Float(cell.x)), 0, z(Float(cell.y))) }

    /// How high the ground is, also on the stairs before the first row and after the last.
    public static func ground(atZ z: Float) -> Float {
        let row = z + 12.5, last = Float(Maze.height) + 0.5
        if row < 0.5 { return min(rise, (0.5 - row) * rise / stairs) }
        if row > last { return max(-rise, (last - row) * rise / stairs) }
        return 0
    }
}

/// A point on the snake's way, and where the way goes from there.
public struct Place: Sendable {
    public var at: Vector
    public var forward: Vector

    public init(at: Vector, forward: Vector) {
        self.at = at
        self.forward = forward
    }

    public var right: Vector { simd_normalize(Vector(-forward.z, 0, forward.x)) }
}

/// Anything that a snake can lie on. A way is measured in cells.
public protocol Way {
    func place(_ along: Float) -> Place
}

/// The way of the snake through a maze.
///
/// The rules put the head into a cell all at once, and it is there until the next step. A key in that time turns it in this
/// cell. So during that time the nose goes through this very cell, from the edge where it came in to the edge where it goes
/// out: what one sees is where a key works. When it runs into a wall, it touches the wall.
///
/// The rules take the key at the end of the step, but `aim` knows it as soon as it is pressed, and the nose turns at once. If
/// it was past the middle of the cell by then, it swings over to where it would be, in a few hundredths of a second.
public struct Trail: Way, Codable, Sendable {
    struct Step: Sendable {
        var cell: Cell
        var from, to: Direction
    }

    /// The snake comes in with six cells and grows from there.
    public static let firstLength = 6
    static let steps = 1024  // more than there are cells in a maze
    static let spacing: Float = 0.25, shifts = 64

    /// The numbers of the cells that the rules have the head and the tail in.
    public var head = 0, tail = 0
    public private(set) var noseFrom: Float = -1, noseTo: Float = -1
    public private(set) var tailFrom = -Float(firstLength), tailTo = -Float(firstLength)
    /// Where the nose was in the last picture.
    public private(set) var nose: Float = -1
    public private(set) var end = -Float(firstLength)

    private var way: [Step]
    /// How far the snake still is from its way after a key that came late, at points along the way.
    private var shift = [Vector](repeating: .zero, count: shifts)

    /// The snake is before the entrance, or before another door.
    public init(at door: Cell = Maze.entrance, _ direction: Direction = .up) {
        way = (0..<Trail.steps).map { i in
            let number = i < Trail.steps / 2 ? i : i - Trail.steps
            return Step(cell: Cell(door.x + direction.x * number, door.y + direction.y * number), from: direction, to: direction)
        }
    }

    subscript(number: Int) -> Step {
        get { way[number & (Trail.steps - 1)] }
        set { way[number & (Trail.steps - 1)] = newValue }
    }

    public func cell(_ number: Int) -> Cell { self[number].cell }

    private static func slot(_ number: Int) -> Int { number & (shifts - 1) }

    /// Where the way is after so many cells. It is round in the corners.
    public func place(_ along: Float) -> Place {
        let whole = along.rounded(.down), part = along - whole
        let step = self[Int(whole)]
        let middle = World.middle(step.cell)
        let from = Vector(Float(step.from.x), 0, Float(step.from.y)), to = Vector(Float(step.to.x), 0, Float(step.to.y))
        var at: Vector, forward: Vector
        if step.from == step.to {
            at = middle + from * (part - 0.5)
            forward = from
        } else {
            let angle = part * .pi / 2
            at = middle + (to - from) * 0.5 + (from * sin(angle) - to * cos(angle)) * 0.5
            forward = from * cos(angle) + to * sin(angle)
        }
        let sample = (along / Trail.spacing).rounded(.down)
        let near = shift[Trail.slot(Int(sample))], next = shift[Trail.slot(Int(sample) + 1)]
        at += mix(near, next, along / Trail.spacing - sample)
        let bent = forward + (next - near) / Trail.spacing
        if bent.x * bent.x + bent.z * bent.z > 0.01 { forward = simd_normalize(bent) }
        at.y = World.ground(atZ: at.z)
        let slope = World.ground(atZ: at.z + forward.z * 0.2) - at.y
        forward = simd_normalize(forward + Vector(0, slope * 5, 0))
        return Place(at: at, forward: forward)
    }

    /// The snake leaves the cell of its head to this side. What is already past the place where the way changes stays where it
    /// is for now, and `settle` brings it over.
    public mutating func aim(_ direction: Direction) {
        let ahead = 12, first = Int(Float(head) / Trail.spacing)
        let along = { [head, nose] (i: Int) in min(Float(head) + Float(i) * Trail.spacing, nose) }
        let changes = self[head].to != direction && nose > Float(head)
        let before = changes ? (0..<ahead).map { place(along($0)).at } : []
        self[head].to = direction
        self[head + 1] = Step(cell: self[head].cell.next(direction), from: direction, to: direction)
        guard changes else { return }
        // all of them first, as they are part of what place() says
        let now = (0..<ahead).map { place(along($0)).at }
        for i in 0..<ahead {
            var away = before[i] - now[i]
            away.y = 0
            shift[Trail.slot(first + i)] += away
        }
    }

    /// Quicker when the snake is: `step` is how long it is in a cell now, in seconds.
    public mutating func settle(for seconds: Float, step: Float) {
        let keep = exp(-seconds / max(min(0.030, 0.35 * step), 0.001))
        for i in shift.indices { shift[i] *= keep }
    }

    /// How much of the step is done, from 0 to 1.
    public mutating func move(_ done: Float) {
        nose = mix(noseFrom, noseTo, done)
        end = mix(tailFrom, tailTo, done)
    }

    /// From where it is now to this place, during the next step.
    public mutating func go(nose to: Float, tail: Float) {
        noseFrom = noseTo
        tailFrom = tailTo
        noseTo = to
        tailTo = tail
    }

    /// It stays where it is.
    public mutating func stay() {
        noseFrom = noseTo
        tailFrom = tailTo
    }

    // MARK: In a file

    private enum CodingKeys: String, CodingKey {
        case head, tail, nose, end, now, first, sides
    }

    /// Only the part that the snake lies on, and a little behind it. Each cell is beside the one before, so the sides are enough.
    public func encode(to encoder: any Encoder) throws {
        var file = encoder.container(keyedBy: CodingKeys.self)
        try file.encode(head, forKey: .head)
        try file.encode(tail, forKey: .tail)
        try file.encode([noseFrom, noseTo], forKey: .nose)
        try file.encode([tailFrom, tailTo], forKey: .end)
        try file.encode([nose, end], forKey: .now)
        let first = Trail.first(tail: tail, head: head)
        try file.encode(self[first].cell, forKey: .first)
        try file.encode(([self[first].from] + (first...head + 1).map { self[$0].to }).map { "\($0.rawValue)" }.joined(), forKey: .sides)
    }

    public init(from decoder: any Decoder) throws {
        self.init()
        let file = try decoder.container(keyedBy: CodingKeys.self)
        head = try file.decode(Int.self, forKey: .head)
        tail = try file.decode(Int.self, forKey: .tail)
        let noses = try file.decode([Float].self, forKey: .nose), tails = try file.decode([Float].self, forKey: .end)
        let now = try file.decode([Float].self, forKey: .now)
        let sides = try file.decode(String.self, forKey: .sides).compactMap { $0.wholeNumberValue.flatMap(Direction.init) }
        let first = Trail.first(tail: tail, head: head)
        guard noses.count == 2, tails.count == 2, now.count == 2, -Trail.steps...Trail.steps * 64 ~= head, first <= head, sides.count == head + 3 - first else {
            throw DecodingError.dataCorruptedError(forKey: .sides, in: file, debugDescription: "This is not the way of a snake.")
        }
        (noseFrom, noseTo, tailFrom, tailTo, nose, end) = (noses[0], noses[1], tails[0], tails[1], now[0], now[1])
        var cell = try file.decode(Cell.self, forKey: .first)
        for i in 1..<sides.count {
            self[first + i - 1] = Step(cell: cell, from: sides[i - 1], to: sides[i])
            cell = cell.next(sides[i])
        }
    }

    private static func first(tail: Int, head: Int) -> Int { max(min(tail, head - 80) - 8, head - steps + 8) }

    // MARK: The next step

    /// The head goes on to the next cell.
    mutating func advance(_ direction: Direction) {
        aim(direction)
        head += 1
    }

    /// Straight up the stairs, where there are no rules.
    mutating func climb() {
        let last = self[head].cell
        head += 1
        self[head] = Step(cell: Cell(Maze.door, last.y - 1), from: .up, to: .up)
    }
}
