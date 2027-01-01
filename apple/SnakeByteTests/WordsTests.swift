import Foundation
import SnakeByteArt
import SnakeByteKit
import SwiftUI
import Testing
@testable import SnakeByte

private nonisolated let languages = ["en", "de", "fr", "es", "pt-BR", "it", "nb"]

@Suite("The words of the game, in every language", .serialized) @MainActor struct WordsTests {
    /// All texts of one language, as they are in the app
    private func texts(_ language: String) throws -> [String: String] {
        let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        var all: [String: String] = [:]
        if let strings = NSDictionary(contentsOf: folder.appending(path: "Localizable.strings")) as? [String: String] { all = strings }
        if let plurals = NSDictionary(contentsOf: folder.appending(path: "Localizable.stringsdict")) as? [String: [String: Any]] {
            for (key, forms) in plurals {
                for case let form as [String: String] in forms.values {
                    for (name, text) in form where !name.hasPrefix("NSString") { all["\(key) \(name)"] = text }
                }
            }
        }
        return all
    }

    @Test("Nothing is left in English, and the letters of the game can write all of it", arguments: languages.dropFirst()) func complete(language: String) throws {
        let here = try texts(language), first = try texts("de")
        let kinds = { (texts: [String: String]) in Set(texts.keys.filter { !$0.hasSuffix(" many") }) }
        #expect(here.count > 110 && kinds(here) == kinds(first))
        for (key, text) in here {
            let plain = text.replacing(/%(\d+\$)?(lld|@|arg)/, with: "1")
            #expect(!text.isEmpty && Letters.know(plain), "\(key): \(text)")
            #expect(text.matches(of: /%/).count == key.matches(of: /%/).count, "\(key): \(text)")
        }
    }

    @Test("The app has all the languages, and words follow the one that is asked for") func languagesOfTheApp() {
        #expect(Set(Bundle.main.localizations).subtracting(["Base"]) == Set(languages))
        let go: Words = .said("The gate is open"), maze: Words = .said("Maze \(7)"), seconds = Words.said(ResultView.time(1))
        #expect(go.text(in: Locale(identifier: "nb")) == "Porten er åpen" && go.text(in: Locale(identifier: "de")) == "Das Tor ist offen")
        #expect(maze.text(in: Locale(identifier: "fr")) == "Labyrinthe 7" && Words.asItIs("48210").text(in: Locale(identifier: "de")) == "48210")
        #expect(seconds.text(in: Locale(identifier: "nb")) == "Du holdt ut i 1 sekund" && Words.said(ResultView.time(59)).text(in: Locale(identifier: "en")) == "You lasted 59 seconds")
        #expect(Words.said(ResultView.time(272)).text(in: Locale(identifier: "es")) == "Aguantaste 4:32")
        #expect(Words.said(.open).text(in: Locale(identifier: "de")) == "Offen" && BlockZone.titles.count == BlockZone.all.count)
        #expect(BlockZone.titles.map { Words.said($0).text(in: Locale(identifier: "en")) } == BlockZone.all.map(\.name))
    }

    #if !os(visionOS)
    private static let play = Play(shop: Shop(isThere: false))

    /// How large something is when there is so much room for it, in one language
    private func size(_ view: some View, _ language: String, wide: CGFloat, unit: CGFloat, in play: Play? = nil) -> CGSize {
        let picture = ImageRenderer(content: view.environment(play ?? Self.play).environment(\.unit, unit).environment(\.isStill, true).environment(\.language, Locale(identifier: language)))
        picture.proposedSize = ProposedViewSize(width: wide, height: nil)
        picture.scale = 2
        return CGSize(width: CGFloat(picture.cgImage?.width ?? 9999) / 2, height: CGFloat(picture.cgImage?.height ?? 9999) / 2)
    }

    /// The same without a picture, which is much quicker
    private func measure(_ view: some View, _ language: String, unit: CGFloat, scale: CGFloat = 2) -> CGSize {
        let picture = ImageRenderer(content: view.fixedSize().environment(Self.play).environment(\.unit, unit).environment(\.isStill, true).environment(\.language, Locale(identifier: language)))
        picture.scale = scale
        var found = CGSize(width: 9999, height: 9999)
        picture.render { size, _ in found = size }
        return found
    }

    private struct Screen: CustomTestStringConvertible {
        let wide: CGFloat, high: CGFloat, side: CGFloat, bottom: CGFloat
        var testDescription: String { "\(Int(wide)) x \(Int(high))" }
        var insets: EdgeInsets { EdgeInsets(top: 0, leading: side, bottom: bottom, trailing: side) }
        func plan(_ duel: Match.Mode? = nil) -> Plan {
            Plan(CGSize(width: wide, height: high), insets, unit: GameView.unit(CGSize(width: wide, height: high)), lines: 4, duel: duel)
        }
    }

    private static let screens = [
        Screen(wide: 874, high: 402, side: 62, bottom: 21), Screen(wide: 667, high: 375, side: 0, bottom: 0), Screen(wide: 402, high: 874, side: 0, bottom: 34),
        Screen(wide: 375, high: 667, side: 0, bottom: 0), Screen(wide: 1194, high: 834, side: 0, bottom: 20), Screen(wide: 1280, high: 720, side: 0, bottom: 0),
    ]

    /// No word is much smaller than it should be.
    private func check(_ what: String, least: CGFloat = 0.62) {
        for (text, size) in Sign.shrunk where size < least { Issue.record("\(what): \(text) has only \(Int(size * 100)) percent of its size") }
        Sign.shrunk = [:]
    }

    @Test("Every page fits on every screen", arguments: languages) func pages(language: String) {
        let play = Play(shop: Shop(isThere: false))
        play.meet(controllers: 2)
        play.take(.two)
        let match = Climbers(minute: 1, second: 2, stages: [play.stage], sound: Sound(), controls: play.controls)
        let race = Race(.together, maze: 1, of: 1...30, seed: 1, stages: [play.stage], sound: Sound(), controls: play.controls)
        let title: [Play.Choice] = [
            .init(kind: .play, title: "Continue maze \(28)"), .init(kind: .scores, title: "New game"), .init(kind: .two, title: "Two players"), .init(kind: .names, title: "High scores"),
            .init(kind: .tower, title: "All \(30) mazes", value: .said(LocalizedStringResource("shop.open", defaultValue: "Open"))), .init(kind: .later, title: "Save for later"),
            .init(kind: .end, title: "End the game"), .init(kind: .climbs, title: "Maze \(28)", value: .said("Stage \(4)   \("123456")")), .init(kind: .buy, title: "Open all \(30)", value: .asItIs("R$ 24,90")),
            .init(kind: .restore, title: "Restore purchase"),
        ]
        let below: [Play.Choice] = [.init(kind: .back, title: "Done"), .init(kind: .boards, title: "Leaderboards"), .init(kind: .challenge, title: "Challenge")]
        for screen in Self.screens {
            let plan = screen.plan(), unit = plan.unit, room = screen.wide - 2 * screen.side - plan.edge.leading - plan.edge.trailing
            func fits(_ view: some View, _ what: String, least: CGFloat = 0.62) {
                let size = size(view, language, wide: room, unit: unit, in: play)
                #expect(size.width <= max(room, screen.wide - 2 * screen.side) + 1, "\(what) on \(screen.testDescription): \(size.width) of \(room)")
                check("\(what) on \(screen.testDescription)", least: least)
            }
            fits(MenuView(choices: title, chosen: 0), "menu")
            for _ in 0..<5 {
                play.press(.down)
                fits(TwoView(isFlat: plan.isLow), "two players")
            }
            fits(TowerView(isFlat: plan.isLow), "tower")
            fits(PausedView(isLow: plan.isLow, title: "Your climbs"), "your climbs")
            for (seconds, rank) in [(59, nil), (3599, 1), (3599, 8)] as [(Int, Int?)] { fits(ResultView(result: Play.Result(score: 123_456, seconds: seconds, entry: nil, rank: rank)), "result") }
            fits(ScoresView(scores: HighScores(), mine: [], choices: below, chosen: 0, isFlat: plan.isLow), "high scores")
            fits(WonView(match: match, isLow: plan.isLow), "who has won")
            fits(WonView(match: race, isLow: plan.isLow), "who has won")
            for words in 1...3 { fits(RoofView(words: words, stage: 4).frame(height: 300), "roof") }
        }
    }

    @Test("How to play fits on every screen, whatever one steers with, and can be read", arguments: languages) func help(language: String) {
        let screens = Self.screens + [Screen(wide: 834, high: 1194, side: 0, bottom: 20), Screen(wide: 951, high: 669, side: 0, bottom: 34), Screen(wide: 800, high: 600, side: 0, bottom: 0)]
        for screen in screens {
            let plan = screen.plan(), room = CGSize(width: screen.wide - 2 * screen.side - plan.edge.leading - plan.edge.trailing, height: screen.high - screen.bottom - plan.edge.top - plan.edge.bottom)
            for hands in Hands.allCases {
                var last = CGSize.zero
                let best = HelpView.sizes(isWide: !plan.isHigh).first {
                    last = measure(HelpPage(hands: hands, isWide: !plan.isHigh, size: $0), language, unit: plan.unit)
                    return last.width <= room.width && last.height <= room.height
                }
                #expect(best != nil, "\(hands) on \(screen.testDescription): \(last) in \(room)")
                // no word is so long that it had to be made smaller
                check("how to play with \(hands) on \(screen.testDescription)", least: 0.99)
            }
            var last = CGSize.zero
            let best = HelpView.sizes(isWide: !plan.isHigh).first {
                last = measure(PrivacyPage(isWide: !plan.isHigh, size: $0), language, unit: plan.unit)
                return last.width <= room.width && last.height <= room.height
            }
            #expect(best != nil, "privacy on \(screen.testDescription): \(last) in \(room)")
            check("privacy on \(screen.testDescription)", least: 0.99)
        }
    }

    @Test("How to play also fits on the half of an iPhone Duo that is half open", arguments: languages) func helpOnBoard(language: String) throws {
        let insets = EdgeInsets(top: 62, leading: 0, bottom: 34, trailing: 0)
        for plan in [
            Plan(CGSize(width: 669, height: 951), insets, unit: 0.92, lines: 5, fold: CGRect(x: 0, y: 455.5, width: 669, height: 40)),
            Plan(CGSize(width: 951, height: 669), insets, unit: 0.92, lines: 5, fold: CGRect(x: 455.5, y: 0, width: 40, height: 669)),
        ] {
            // as in Board
            let board = try #require(plan.board), edge = plan.boardEdge, around = 2 * (plan.margin + 8) * plan.unit, isWide = board.width > board.height
            let room = CGSize(width: board.width - edge.leading - edge.trailing - around, height: board.height - edge.top - edge.bottom - around)
            for hands in Hands.allCases {
                var last = CGSize.zero
                let best = HelpView.sizes(isWide: isWide).first {
                    last = measure(HelpPage(hands: hands, isWide: isWide, size: $0).environment(\.isOnPlate, true).environment(\.isOnBoard, true), language, unit: plan.unit * 1.1, scale: 3)
                    return last.width <= room.width && last.height <= room.height
                }
                #expect(best != nil, "\(hands), \(isWide ? "on a table" : "as a book"): \(last) in \(room)")
            }
            var last = CGSize.zero
            let best = HelpView.sizes(isWide: isWide).first {
                last = measure(PrivacyPage(isWide: isWide, size: $0).environment(\.isOnPlate, true).environment(\.isOnBoard, true), language, unit: plan.unit * 1.1, scale: 3)
                return last.width <= room.width && last.height <= room.height
            }
            #expect(best != nil, "privacy, \(isWide ? "on a table" : "as a book"): \(last) in \(room)")
        }
    }

    @Test("A sentence is broken into as few lines as possible, and none is wider than the others by much") func sentences() {
        let text = "Then the gate at the top opens. That is the way up."
        let whole = Letters.blocks(text).columns
        #expect(Saying.lines(of: text, columns: whole) == [text])
        let two = Saying.lines(of: text, columns: whole * 3 / 4)
        #expect(two.count == 2 && two.joined(separator: " ") == text)
        #expect(abs(Letters.blocks(two[0]).columns - Letters.blocks(two[1]).columns) < whole / 4)
    }

    @Test("Every word that comes and goes fits above the maze", arguments: languages) func banners(language: String) {
        let banners: [Play.Banner] = [
            .init(text: "Maze \(28)", below: .said("Steer to go on")), .init(text: "Too late", below: .said("Three more apples")), .init(text: "The gate is open"), .init(text: "Perfect"),
            .init(text: "The way is free"), .init(text: "Game over", below: .said("Score \("123456")")), .init(text: "Maze \(1)", below: .said("Most of the ten apples wins")),
            .init(text: "Maze \(1)", below: .said("First one out at the top wins")), .init(text: "Green wins the maze"), .init(text: "Blue wins the maze"),
            .init(text: "Both at once", below: .said("Nobody wins this maze")), .init(text: "The next apple wins"), .init(text: "Maze \(1)", below: .said("The higher score wins")),
            .init(text: "Congratulations", below: .said("Go on to stage \(4)")), .init(text: "Press the ring", below: .said("Swiping does not steer")),
        ]
        for screen in Self.screens {
            for duel in [nil, .score] as [Match.Mode?] {
                let plan = screen.plan(duel), room = duel == nil ? screen.wide - 2 * screen.side : plan.halves[0].width
                for banner in banners {
                    #expect(size(BannerView(banner: banner), language, wide: room, unit: plan.unit).width <= room + 1, "\(banner.text.key) on \(screen.testDescription)")
                }
                check("banners on \(screen.testDescription)", least: 0.8)
            }
        }
    }

    @Test("The numbers have room for their words", arguments: languages) func numbers(language: String) {
        for screen in Self.screens {
            for gateIsOpen in [false, true] {
                let plan = screen.plan(), room = screen.wide - 2 * screen.side - plan.edge.leading - plan.edge.trailing
                let numbers = Play.Numbers(score: 123_456, lives: 28, stage: 4, maze: 28, apples: 13, extra: gateIsOpen ? 0 : 3, time: 0.5, gateIsOpen: gateIsOpen)
                for stage in [1, 4] {
                    var shown = numbers
                    shown.stage = stage
                    let signs = NumbersView(numbers: shown, best: 654_321, isStrip: plan.isStrip, isNarrow: plan.isLow && !plan.isStrip)
                    let high = size(signs.frame(height: plan.isStrip ? 200 * plan.unit : nil), language, wide: room, unit: plan.unit).height
                    #expect(plan.isStrip || high <= plan.panel.height + 1)
                    check("numbers at stage \(stage) on \(screen.testDescription)", least: 0.41)
                }

                let duel = screen.plan(.together), side = Race.Side(eaten: 10, won: 3, left: 10)
                let both = size(DuelNumbers(sides: [side, side], isStrip: duel.isStrip, isNarrow: duel.isLow && !duel.isStrip), language, wide: screen.wide - 2 * duel.away * duel.unit, unit: duel.unit)
                #expect(both.width <= screen.wide - 2 * duel.away * duel.unit + 1 && both.height <= (duel.isStrip ? DuelNumbers.strip * duel.unit : duel.panel.height) + 1)
                check("numbers of a race on \(screen.testDescription)", least: 0.5)

                for mode in [Match.Mode.apart, .score] {
                    let halves = screen.plan(mode), edge = halves.halfEdge(1), room = halves.halves[1].width - edge.leading - edge.trailing
                    let race = Race.Side(eaten: 13, won: 3, left: 10, extra: 3, time: 0.5, gateIsOpen: gateIsOpen)
                    let strip = mode == .apart
                        ? size(HalfNumbers(player: 1, side: race, hasPause: true, isTight: halves.isTight(for: HalfNumbers.width)), language, wide: room, unit: halves.unit)
                        : size(ClimberNumbers(player: 1, numbers: numbers, hasPause: true, isTight: halves.isTight(for: ClimberNumbers.width)), language, wide: room, unit: halves.unit)
                    #expect(strip.width <= room + 1 && strip.height <= HalfNumbers.height * halves.unit + 1, "\(mode) on \(screen.testDescription): \(strip.width) of \(room)")
                    check("numbers of a half on \(screen.testDescription), \(mode)", least: 0.45)
                }
            }
        }
    }
    #endif
}
