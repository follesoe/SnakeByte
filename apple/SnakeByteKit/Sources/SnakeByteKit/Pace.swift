/// How quick the snake is in the first mazes, as a part of the pace of the original.
///
/// Whoever plays for the first time gets three mazes to find the way around in. It is only the clock that goes slower: the
/// snake has as many steps for an apple as ever, and the points are the same. From maze 4 on, and in all mazes from the second
/// stage on, everything is as quick as in 1983.
public enum Pace {
    static let first = [0.75, 0.85, 0.95]

    public static func of(maze: Int, stage: Int = 1) -> Double {
        stage == 1 && first.indices.contains(maze - 1) ? first[maze - 1] : 1
    }
}
