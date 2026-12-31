/// What a climb can be remembered for. The names are those that Game Center knows, so they can't change any more.
public enum Trophy: String, CaseIterable, Codable, Sendable {
    case firstGate = "gate"
    case second = "part2", third = "part3", fourth = "part4", fifth = "part5"
    case roof
    case faster = "stage2", evenFaster = "stage3", fastest = "stage4"

    /// All that a climb has earned when it is here, also on the way.
    public static func earned(maze: Int, stage: Int, isOnTheRoof: Bool = false) -> Set<Trophy> {
        let mazes = stage > 1 ? Maze.count + 1 : isOnTheRoof ? Maze.count + 1 : maze
        let climbed: [(Int, Trophy)] = [(2, .firstGate), (7, .second), (13, .third), (19, .fourth), (25, .fifth), (31, .roof)]
        let stages: [(Int, Trophy)] = [(2, .faster), (3, .evenFaster), (4, .fastest)]
        return Set(climbed.filter { mazes >= $0.0 }.map(\.1) + stages.filter { stage >= $0.0 }.map(\.1))
    }
}
