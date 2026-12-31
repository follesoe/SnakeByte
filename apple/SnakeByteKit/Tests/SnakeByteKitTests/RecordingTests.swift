import Foundation
import Testing
@testable import SnakeByteKit

/// A game that the original program played, made by tools/record.js.
extension Recording: CustomTestStringConvertible {
    public var testDescription: String { name }

    static let all: [Recording] = {
        let files = Bundle.module.urls(forResourcesWithExtension: "txt", subdirectory: "Recordings") ?? []
        return files.sorted { $0.path < $1.path }.compactMap(Recording.init)
    }()
}

/// The original's screen, by the characters of its drawings.
struct Screen {
    private var pictures: [Cell: UInt32] = [:]
    private var bar = [UInt32](repeating: 0, count: 26)

    mutating func show(_ event: Game.Event) {
        switch event {
        case .cleared: self = Screen()
        case .brick(let brick, let cell): pictures[cell] = UInt32(166 + 2 * brick)
        case .floor(let cell): pictures[cell] = 0
        case .apple(let cell): pictures[cell] = 162
        case .body(let from, let to, let cell): pictures[cell] = UInt32(204 + 8 * from.rawValue + 2 * to.rawValue)
        case .head(let direction, let cell): pictures[cell] = UInt32(188 + 2 * direction.rawValue)
        case .tail(let direction, let cell): pictures[cell] = UInt32(196 + 2 * direction.rawValue)
        case .time(let steps):
            let blocks = steps >> 3
            if blocks > 0 { for i in 1...blocks { bar[20 - i] = 238 } }
            bar[19 - blocks] = UInt32(254 - 2 * (steps & 7))
            bar[18 - blocks] = 0
        default: break
        }
    }

    var sum: UInt32 {
        var sum: UInt32 = 0
        for x in 1...Maze.width {
            for y in 1...Maze.height { sum = sum &* 31 &+ (pictures[Cell(x, y)] ?? 0) }
        }
        for y in 11...19 { sum = sum &* 31 &+ bar[y] }
        return sum
    }
}

/// Everything the game knows, in the words of ../../../megadrive/test/original.js.
func describe(_ game: Game, _ rounds: Int, _ screen: Screen) -> String {
    var field: UInt32 = 0
    for x in 1...Maze.width {
        for y in 1...Maze.height { field = field &* 31 &+ UInt32(game[Cell(x, y)].rawValue) }
    }
    let flags = [game.allEaten, game.mazeOver, game.dead, game.gameOver, game.flawless].map { $0 ? "1" : "0" }.joined()
    let hex = { (number: UInt32) in String(repeating: "0", count: 8 - String(number, radix: 16).count) + String(number, radix: 16) }
    return "\(rounds) head \(game.head.x),\(game.head.y),\(game.direction.rawValue) "
        + "tail \(game.tail.x),\(game.tail.y),\(game.tailDirection.rawValue) apples \(game.apples)+\(game.extra) "
        + "maze \(game.maze) stage \(game.stage) lives \(game.lives) growing \(game.growing) "
        + "timer \(game.timer) delay \(game.delay)/\(game.firstDelay) score \(game.score) "
        + "flags \(flags) seed \(game.seed) field \(hex(field)) picture \(hex(screen.sum))"
}

func numberOf(_ text: String) -> UInt32 {
    text.utf8.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 }
}

@Test("There are recordings of all mazes") func recordings() {
    #expect(Recording.all.count == 43)
    #expect(Recording.all.map(\.pauses.count).reduce(0, +) > 20000)
}

@Test("Every pause is as in the original", arguments: Recording.all) func sameAsTheOriginal(_ recording: Recording) {
    var game = Game(minute: recording.minute, second: recording.second)
    var screen = Screen()
    var keys = recording.keys[...]
    var pause = 0
    while pause < recording.pauses.count {
        switch game.advance(nextKey: { keys.popFirst() ?? nil }) {
        case .pause(let rounds, _):
            game.events.forEach { screen.show($0) }
            let line = describe(game, rounds, screen)
            guard numberOf(line) == recording.pauses[pause] else {
                Issue.record("pause \(pause + 1) of \(recording.pauses.count) is another one: \(line)")
                return
            }
            pause += 1
        case .waiting:
            game.events.forEach { screen.show($0) }
            if keys.isEmpty { return }
        case .over:
            game.start()
        }
    }
}
