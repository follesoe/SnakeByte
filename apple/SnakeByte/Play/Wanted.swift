import Foundation
import SnakeByteKit

#if DEBUG
/// What the app was asked for when it was started: to look at one place of the game, or to take pictures.
struct Wanted {
    var maze: Int?
    var camera: Camera.Mode?
    var recording: Recording?
    var page: String?
    /// Two that play by themselves
    var duel: Match.Mode?
    /// As if there were so many game controllers
    var pads: Int?
    /// Where to stand still, see `Play.stand`
    var moments: String?

    init(_ arguments: UserDefaults = .standard) {
        maze = arguments.integer(forKey: "maze") > 0 ? min(Maze.count, arguments.integer(forKey: "maze")) : nil
        recording = arguments.string(forKey: "recording").flatMap { Recording(URL(filePath: $0)) }
        camera = arguments.string(forKey: "camera").flatMap(Camera.Mode.init)
        page = arguments.string(forKey: "page")
        duel = arguments.string(forKey: "duel").flatMap(Match.Mode.init)
        pads = arguments.object(forKey: "pads") == nil ? nil : arguments.integer(forKey: "pads")
        moments = arguments.string(forKey: "moments")
    }
}
#endif
