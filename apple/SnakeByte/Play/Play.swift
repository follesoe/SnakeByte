#if os(macOS)
import AppKit
#else
import UIKit
#endif
import Foundation
import Observation
import RealityKit
import SnakeByteArt
import SnakeByteKit
import simd

/// The game from the title screen to the high scores. The views show what is in here, and the stage draws it.
@MainActor @Observable final class Play {
    enum Page: Equatable {
        case loading, title, maze, paused, roof
        /// How to play, and behind it what the game knows about the player
        case help, privacy
        /// More than one climb can go on.
        case climbs
        /// Here the free part ends.
        case tower
        /// How the game went
        case result
        /// The player writes a name.
        case name
        case scores
        /// Two players choose how they want to play, and then do.
        case two, duel
        /// Who has won
        case won
    }

    /// What the signs around the picture say
    struct Numbers: Equatable {
        var score = 0, lives = 3, stage = 1, maze = 1
        var apples = 10, extra = 0
        /// How much of the time for this apple is left, from 0 to 1
        var time = 1.0
        var gateIsOpen = false

        /// Few get past the roof, and until then nobody needs to know that there are stages.
        var hasStages: Bool { stage > 1 }
    }

    /// The maze from above, for cameras that do not see all of it
    struct Map: Equatable {
        var maze: Int
        /// From the tail to the head
        var snake: [Cell]
        var apples: [Cell]
        var gateIsOpen: Bool
    }

    struct Banner: Equatable {
        enum Mood { case good, special, bad, plain }

        var id = 0
        var text: LocalizedStringResource, below: Words? = nil
        var mood = Mood.good
        var seconds: Double?
        /// The snake is above, where the words would be.
        var isLow = false
    }

    struct Result: Equatable {
        var score: Int, seconds: Int
        var entry: HighScores.Entry.ID?
        var rank: Int?
    }

    /// A line in a menu. Some have a price or a score beside them.
    struct Choice: Identifiable, Equatable {
        enum Kind: Hashable {
            case play, scores, help, music, goOn, later, end
            /// What the game knows about the player, and the page about that on the web
            case privacy, web
            /// A climb from another day, or the way to all of them
            case climb(UUID), climbs
            case back, boards, challenge
            /// The way to the rest of the mazes, and what one can do there
            case tower, buy, restore
            /// A game for two, where it begins, and the same once more
            case two, duel(Match.Mode), world, again
            /// Those who are on the list write their names.
            case names
        }

        var kind: Kind
        var title: LocalizedStringResource
        var value: Words?
        var id: Kind { kind }
    }

    private(set) var page = Page.loading
    /// Whether the game plays its music, which is the only thing one can set
    private(set) var hasMusic = UserDefaults.standard.object(forKey: Kept.key("music")) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(hasMusic, forKey: Kept.key("music"))
            sound.hasMusic = hasMusic
        }
    }
    private(set) var numbers = Numbers()
    /// The part of the way up that can be seen
    private(set) var zone = 0
    private(set) var map: Map?
    private(set) var banner: Banner?
    /// Nothing can be seen for a moment.
    private(set) var isDark = true
    private(set) var choice = 0
    private(set) var result: Result?
    private(set) var highScores = HighScores()
    private(set) var climbs = SavedClimbs()
    /// How long the snake has been on the roof, in words that change now and then
    private(set) var roofWords = 0
    var name = ""
    /// The game for two, from its first maze until it is left
    private(set) var match: Match?
    /// Who would steer with what
    private(set) var seats = Seats()
    /// The world where the next race begins
    private(set) var world = 0
    /// The places on the list that two players have won, and who of them writes a name now
    private(set) var entries: [HighScores.Entry.ID?] = [nil, nil]
    private(set) var writer: Int?
    /// What they have written, until they are back at the title
    @ObservationIgnored private var names = Match.names()

    @ObservationIgnored let stage = Stage()
    /// The maze of the second player, once it was needed
    @ObservationIgnored private(set) var second: Stage?
    @ObservationIgnored let controls = Controls()
    #if os(tvOS) || os(iOS)
    @ObservationIgnored let drawing = Drawing()
    #endif
    @ObservationIgnored private let kept = Kept()
    @ObservationIgnored let gameCenter = GameCenter()
    @ObservationIgnored let shop: Shop
    @ObservationIgnored let sound = Sound()
    @ObservationIgnored private var climb = Climb(minute: 0, second: 0)
    /// Which one it is, on all devices
    @ObservationIgnored private var climbID = UUID()
    /// The one that the player wants to go on with, once the tower is open
    @ObservationIgnored private var wanted: UUID?
    /// When it was kept by this device
    @ObservationIgnored private var keptAt = Date.distantPast
    /// Whether it is a real one. A recording is not, and neither is one that began in the middle.
    @ObservationIgnored private var counts = false
    @ObservationIgnored private var wanderer = Wanderer()
    @ObservationIgnored private var ending: Ending?
    @ObservationIgnored private var sight = Sight()
    @ObservationIgnored private var now = 0.0
    /// Things that happen a little later, by the clock of the pictures
    @ObservationIgnored private var later: [(at: Double, what: () -> Void)] = []
    @ObservationIgnored private var pageSince = 0.0
    /// Counts what is made behind the curtain. Whatever was begun before the last one does not open it any more.
    @ObservationIgnored private var scene = 0
    @ObservationIgnored private var isDemo = false
    /// The snake is coming into a maze, and has not begun to crawl.
    @ObservationIgnored private var hasArrived = false
    @ObservationIgnored private var hasLoaded = false
    /// The next page comes when it is dark. Until then the old one takes no more presses.
    @ObservationIgnored private var isOnItsWay = false {
        // a question that came up now would lie over the maze
        didSet { gameCenter.mayAsk = page == .title && !isOnItsWay }
    }
    /// Something of the system lies over the game, and the remote is for that.
    @ObservationIgnored private var isCovered = false
    /// Where the pad of the remote went down
    @ObservationIgnored private var pressedOn: Page?
    /// The ring of the remote was pressed since the title.
    @ObservationIgnored private var knowsRing = false
    /// A hint about it is on its way.
    @ObservationIgnored private var isHinting = false

    #if DEBUG
    /// It plays by itself.
    @ObservationIgnored var pilot: Pilot?
    #endif

    var best: Int { highScores.best }
    /// What this game has added to the list
    var mine: [HighScores.Entry.ID] { ([result?.entry] + entries).compactMap(\.self) }

    init(shop: Shop = Shop()) {
        self.shop = shop
        controls.heading = { [weak self] in self?.heading(for: $0) }
        controls.press = { [weak self] press, source in
            guard let self else { return }
            #if os(tvOS)
            // in the menus the remote speaks through the system, see Keys
            guard [.maze, .duel].contains(self.page), press.key != nil else { return }
            #endif
            self.press(press, from: source)
        }
        controls.swiped = { [weak self] in self?.hint() }
        controls.center = { [weak self] in self?.center($0) }
        controls.hasChanged = { [weak self] in
            if let self { self.meet(controllers: self.controls.count) }
        }
        seats.pads = controls.count
        sound.hasMusic = hasMusic
        highScores = kept.load("scores") ?? highScores
        climbs = kept.load("climbs") ?? climbs
        kept.hasNews = { [weak self] in self?.meetOthers() }
        shop.hasOpened = { [weak self] in self?.towerOpened() }
        #if os(macOS)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isInFront(false) }
        }
        #endif
    }

    // MARK: From the title to the maze

    func load() async {
        guard !hasLoaded else { return }
        hasLoaded = true
        #if DEBUG
        let wanted = Wanted()
        stage.rig = Camera(mode: wanted.camera ?? .tower)
        #endif
        stage.rig.leans = !Model.isOnTable
        #if DEBUG
        Meter.shared?.say("loading")
        #endif
        await stage.prepare()
        #if DEBUG
        Meter.shared?.say("loaded")
        #endif
        // the player may be somewhere else by now, and coming back wakes it
        if !isCovered { sound.wake() }
        Task { await shop.enter() }
        #if DEBUG
        if let page = wanted.page { show(page) }
        if let pads = wanted.pads { meet(controllers: pads) }
        if Meter.shared != nil { pilot = Pilot() }
        if let moments = wanted.moments { return await stand(in: moments) }
        if let mode = wanted.duel {
            showTitle()
            return start(mode, maze: wanted.maze ?? 1)
        }
        if let recording = wanted.recording {
            isDemo = !UserDefaults.standard.bool(forKey: "counts")
            return begin(Climb(recording))
        } else if let maze = wanted.maze {
            counts = UserDefaults.standard.bool(forKey: "counts")
            return begin(Climb(minute: 1, second: 2, maze: maze))
        }
        #endif
        meetOthers()
        showTitle()
        gameCenter.enter()
    }

    private func showTitle() {
        go(to: .title)
        match = nil
        entries = [nil, nil]
        banner = nil
        wanderer = Wanderer()
        sight = Sight(place: .title)
        zone = 0
        stage.bits?.clear()
        choice = 0
        sound.play(.title)
        scene += 1
        Task { [scene] in
            await stage.blocks?.build(maze: 1)
            // the high scores may be open by now, but the title is still what stands behind them
            guard scene == self.scene else { return }
            stage.blocks?.show(maze: 1, climbing: false)
            isDark = false
        }
    }

    private func start() {
        sound.play(.start)
        controls.rumble(0.3, sharp: 0.3, seconds: 0.12)
        (isDark, isOnItsWay) = (true, true)
        scene += 1
        after(0.28) { [self] in
            let clock = Calendar.current.dateComponents([.minute, .second], from: .now)
            isDemo = false
            counts = true
            climbID = UUID()
            begin(Climb(minute: clock.minute ?? 0, second: clock.second ?? 0))
        }
    }

    /// Into the maze where the climb was left. In the middle of it, it waits until the player steers.
    private func goOn(with id: UUID) {
        // one from a newer version of the game stays where it is
        guard let entry = climbs.entry(id), let climb = entry.file.flatMap(Climb.init) else { return sound.play(.late) }
        guard shop.isOpen(maze: entry.maze) else { return showTower(for: id) }
        sound.play(.start)
        (isDark, isOnItsWay) = (true, true)
        scene += 1
        after(0.28) { [self] in
            isDemo = false
            counts = true
            climbID = id
            self.climb = climb
            result = nil
            Task {
                await stage.blocks?.build(maze: climb.game.maze)
                go(to: .maze)
                // at the entrance it begins like any other maze
                if climb.phase == .waiting { self.climb.resume() }
                enter(climbing: false)
                if climb.phase == .waiting { return }
                say(Banner(text: "Maze \(climb.game.maze)", below: .said("Steer to go on"), isLow: climb.game.head.y <= Maze.height * 2 / 3))
            }
        }
    }

    private func begin(_ climb: Climb) {
        self.climb = climb
        let maze = climb.game.maze
        isDark = true
        result = nil
        numbers = Numbers()
        Task {
            await stage.blocks?.build(maze: maze)
            sight = Sight()
            go(to: .maze)
        }
    }

    private func go(to page: Page) {
        self.page = page
        pageSince = now
        isOnItsWay = false
        // the next one may be somebody else
        if page == .title { knowsRing = false }
    }

    private func after(_ seconds: Double, _ what: @escaping () -> Void) {
        later.append((now + seconds, what))
    }

    // MARK: What the player does

    /// How many lines the menu of the title has
    var titleLines: Int { (climbs.open.isEmpty ? 4 : 5) + (shop.isOpen ? 0 : 1) + (hasTwoPlayers ? 1 : 0) }

    /// The snake stands in front of the first maze that is not free.
    var isAtTower: Bool { page == .tower && sight.place == .maze }

    var choices: [Choice] {
        switch page {
        case .title:
            let open = climbs.open
            let two = hasTwoPlayers ? [Choice(kind: .two, title: "Two players")] : []
            let scores = two + [Choice(kind: .scores, title: "High scores"), Choice(kind: .help, title: "How to play")] + (shop.isOpen ? [] : [Choice(kind: .tower, title: "All \(Maze.count) mazes", value: shop.price.map(Words.asItIs) ?? .said(LocalizedStringResource("shop.open", defaultValue: "Open", comment: "Opens the page where one can buy the rest of the mazes")))]) + [music]
            guard let last = open.first else { return [Choice(kind: .play, title: "Play")] + scores }
            let goOn = open.count > 1 ? Choice(kind: .climbs, title: "Continue") : Choice(kind: .climb(last.id), title: "Continue maze \(last.maze)")
            return [goOn, Choice(kind: .play, title: "New game")] + scores
        case .help: return Play.helpChoices
        case .privacy: return Play.privacyChoices
        case .climbs:
            return climbs.open.map { Choice(kind: .climb($0.id), title: "Maze \($0.maze)", value: $0.stage > 1 ? .said("Stage \($0.stage)   \(String($0.score))") : .asItIs(String($0.score))) } + [Choice(kind: .back, title: "Back")]
        case .two:
            return [
                Choice(kind: .duel(.together), title: "Same maze"), Choice(kind: .duel(.apart), title: "Side by side"),
                Choice(kind: .duel(.score), title: "High score"),
                Choice(kind: .world, title: "First world", value: .said(BlockZone.titles[world])), Choice(kind: .back, title: "Back"),
            ]
        case .won:
            let names = entries.contains { $0 != nil } ? [Choice(kind: .names, title: "Write your names")] : []
            return [Choice(kind: .again, title: "Play again")] + names + [Choice(kind: .back, title: "Done")]
        case .paused where match != nil: return [Choice(kind: .goOn, title: "Go on"), Choice(kind: .end, title: "End the game")]
        case .paused:
            return [Choice(kind: .goOn, title: "Go on")] + (isWorthKeeping ? [Choice(kind: .later, title: "Save for later")] : []) + [Choice(kind: .end, title: "End the game")]
        case .tower:
            let shop = [Choice(kind: .buy, title: "Open all \(Maze.count)", value: shop.price.map(Words.asItIs)), Choice(kind: .restore, title: "Restore purchase")]
            return shop + (isAtTower ? [Choice(kind: .later, title: "Save for later"), Choice(kind: .end, title: "End the game")] : [Choice(kind: .back, title: "Back")])
        case .scores where gameCenter.isIn:
            let challenge = GameCenter.hasChallenges ? [Choice(kind: .challenge, title: "Challenge")] : []
            return [Choice(kind: .back, title: "Done"), Choice(kind: .boards, title: "Leaderboards")] + challenge
        default: return []
        }
    }

    static let helpChoices = [Choice(kind: .back, title: "Back"), Choice(kind: .privacy, title: "Privacy")]
    /// An Apple TV has no browser.
    #if os(tvOS)
    static let privacyChoices = [Choice(kind: .back, title: "Back")]
    #else
    static let privacyChoices = [Choice(kind: .back, title: "Back"), Choice(kind: .web, title: "Read more")]
    #endif

    private var music: Choice {
        Choice(kind: .music, title: LocalizedStringResource("Music", comment: "In the menu of the title: whether the game plays its music"), value: .said(hasMusic
            ? LocalizedStringResource("music.on", defaultValue: "On", comment: "Beside Music: the game plays its music")
            : LocalizedStringResource("music.off", defaultValue: "Off", comment: "Beside Music: the game plays only its effects")))
    }

    func press(_ press: Press, from source: Source = .touch) {
        #if DEBUG
        Diary.write("press \(press) from \(source), \(page), snake \(heading.map(String.init(describing:)) ?? "-")")
        #endif
        guard !gameCenter.isInFront, !shop.isBusy, !isOnItsWay else { return }
        if source == .remote, press.direction != nil, [.maze, .duel].contains(page) { knowsRing = true }
        sound.wake()
        switch page {
        case .loading: break
        case .name: if press == .back { finishName() }
        case .maze: steer(press)
        case .duel:
            if let key = press.key, let player = seats.player(source) { match?.steer(player, key) }
            if [.menu, .back].contains(press) { pause() }
        case .won where now - pageSince < 0.8: break  // the hands are still in the maze
        case .title, .paused, .help, .privacy, .climbs, .tower, .two, .won: choose(press)
        case .scores where !choices.isEmpty: choose(press)
        case .result, .scores, .roof:
            if [.select, .menu, .back].contains(press) { goOn() }
        }
    }

    /// A finger went this way.
    func swipe(_ direction: Direction) {
        if page == .maze { press(Press(direction)) }
    }

    /// Where the snake goes, for a finger that is not quite clear about it
    var heading: Direction? { heading(for: .remote) }

    private func heading(for source: Source) -> Direction? {
        if page == .duel { return seats.player(source).flatMap { match?.heading(of: $0) } }
        return page == .maze && !isDemo ? climb.heading : nil
    }

    /// The middle of the remote chooses. It says so itself, because the system does not take it for a tap when the thumb has only just
    /// come down on the pad, as it does in a hurry.
    private func center(_ isDown: Bool) {
        if isDown { return pressedOn = isCovered ? nil : page }
        // the press that finished a name on the keyboard is not for what comes after it
        if pressedOn == page, !isCovered { press(.select, from: .remote) }
        pressedOn = nil
    }

    /// What the system takes for a tap: a press on a game controller, or on a remote that the controls do not know.
    func select() {
        if controls.pressed.timeIntervalSinceNow < -1 { press(.select) }
    }

    /// Somebody swipes in a maze, where only the ring of the remote steers. Who presses it also swipes, without meaning it, and mostly
    /// just before the press. So this is only for those who have not pressed it since the title, and it waits a moment.
    private func hint() {
        guard [.maze, .duel].contains(page), !isDemo || match != nil, !knowsRing, !isHinting else { return }
        isHinting = true
        after(0.6) { [self] in
            isHinting = false
            guard !knowsRing else { return }
            let words = Banner(text: "Press the ring", below: .said("Swiping does not steer"), seconds: 2.4)
            if page == .duel, let match, let player = seats.player(.remote) {
                // what stays until the next maze is more important
                if let banner = match.banner(for: player), banner.seconds == nil { return }
                match.say(words, to: match.mode.hasHalves ? player : nil)
            } else if page == .maze, climb.isPaused {
                banner?.below = .said("Press the ring")
            } else if page == .maze, [.waiting, .playing].contains(climb.phase), banner?.text.key != words.text.key || banner?.seconds == 0 {
                say(words)
            }
        }
    }

    /// The remote of the Apple TV, or another one, as the system understands it. In a maze the controls are quicker, and this
    /// is only for remotes that they do not know.
    func move(_ direction: Direction) {
        let isQuiet = controls.touched.timeIntervalSinceNow < -1.2
        #if DEBUG
        Diary.write("system \(direction), quiet \(isQuiet)")
        #endif
        switch page {
        case .maze: if isQuiet { press(Press(direction), from: .remote) }
        // the system does not say who it was: a stick that one player holds would also steer the other one
        case .duel: if isQuiet && !controls.hasRemote && !controls.isHeld { press(Press(direction), from: .remote) }
        default: press(Press(direction), from: .remote)
        }
    }

    /// A finger touched the picture and went nowhere. A swipe that was too short is no reason for a pause.
    func tap() {
        switch page {
        #if os(macOS)
        case .maze, .duel: press(.menu)
        #endif
        case .maze where climb.isPaused: press(.select)
        case .result, .roof: press(.select)
        case .scores: goOn()
        default: break
        }
    }

    private func steer(_ press: Press) {
        guard !isDemo else {
            if [.select, .menu, .back].contains(press) { leave() }
            return
        }
        // a climb from another day waits for this
        if climb.isPaused, press == .select || press.key != nil { letGo() }
        switch press {
        case .menu, .back: pause()
        case .select: break
        default: if let key = press.key { climb.type(key) }
        }
    }

    /// The choices are below a page, and not one below the other.
    private var isBesideEachOther: Bool { [.scores, .help, .privacy].contains(page) }

    private func choose(_ press: Press) {
        let choices = choices
        guard choices.indices.contains(choice) else { return choice = 0 }
        switch press {
        case .up, .down,
             .left where isBesideEachOther,
             .right where isBesideEachOther:
            choice = (choice + ([.up, .left].contains(press) ? choices.count - 1 : 1)) % choices.count
            sound.play(.tick, volume: 0.5)
        case .left where page == .two && choices[choice].kind == .world: turnWorld(by: -1)
        case .right where page == .two && choices[choice].kind == .world: turnWorld(by: 1)
        case .left where choices[choice].kind == .music, .right where choices[choice].kind == .music: take(.music)
        case .left, .right, .turnLeft, .turnRight: break
        case .select: take(choices[choice].kind)
        case .menu, .back:
            switch page {
            case .paused: resume()
            case .help, .privacy, .climbs, .scores, .two, .won: take(.back)
            case .tower: take(isAtTower ? .later : .back)
            default: if press == .menu { take(choices[0].kind) }
            }
        }
    }

    /// A line of the menu was touched, or chosen with a button.
    func take(_ kind: Choice.Kind) {
        guard !shop.isBusy, !isOnItsWay else { return }
        sound.wake()
        choice = choices.firstIndex { $0.kind == kind } ?? choice
        switch kind {
        case .play: start()
        case .climb(let id): goOn(with: id)
        case .help, .climbs, .scores:
            sound.play(.tick)
            choice = 0
            go(to: kind == .help ? .help : kind == .climbs ? .climbs : .scores)
        case .back:
            sound.play(.tick)
            choice = 0
            if page == .won { return finishMatch() }
            page == .scores ? goOn() : go(to: page == .privacy ? .help : .title)
        case .privacy:
            sound.play(.tick)
            choice = 0
            go(to: .privacy)
        case .web:
            sound.play(.tick)
            #if os(macOS)
            NSWorkspace.shared.open(PrivacyView.web)
            #elseif !os(tvOS)
            UIApplication.shared.open(PrivacyView.web)
            #endif
        case .two:
            sound.play(.tick)
            choice = 0
            names = Match.names()
            world = min(world, (lastMazeForTwo - 1) / 3)
            go(to: .two)
        case .world: turnWorld(by: 1)
        case .music:
            hasMusic.toggle()
            sound.play(.tick)
        case .duel(let mode): start(mode, maze: 1 + 3 * world)
        case .again:
            guard let match, seats.isReady else { return sound.play(.late) }
            keepNames()
            start(match.mode, maze: match.first)
        case .names:
            sound.play(.tick)
            write(from: 0)
        case .tower:
            sound.play(.tick)
            showTower(for: nil)
        case .buy: Task { await shop.buy() }
        case .restore: Task { await shop.restore() }
        case .boards: gameCenter.showBoards()
        case .challenge: gameCenter.challenge()
        case .goOn: resume()
        case .end where match != nil:
            sound.duck(false)
            guard let climbers = match as? Climbers else { return leave() }
            // what they have by now counts, as for one player
            climbers.end()
            go(to: .duel)
        case .later:
            keep()
            counts = false
            sound.duck(false)
            leave()
        case .end:
            climb.end()
            sound.duck(false)
            go(to: .maze)
        }
    }

    func pause() {
        guard page == .duel || (page == .maze && !isDemo && climb.phase != .over) else { return }
        if match == nil { climb.pause() }
        choice = 0
        // it may be dark after a crash, or between two mazes
        isDark = false
        sound.duck(true)
        go(to: .paused)
        if match == nil { keep() }
    }

    private func resume() {
        if match != nil {
            // both of them need something to steer with
            guard seats.isReady else { return sound.play(.late) }
            sound.duck(false)
            return go(to: .duel)
        }
        letGo()
        sound.duck(false)
        go(to: .maze)
    }

    private func letGo() {
        climb.resume()
        if banner?.seconds == nil { banner = nil }
    }

    /// To what comes next, when there is nothing to choose.
    func goOn() {
        guard now - pageSince > 0.5, !isOnItsWay else { return }
        switch page {
        case .result:
            sound.play(.tick)
            if result?.entry != nil {
                name = UserDefaults.standard.string(forKey: "name") ?? ""
                go(to: .name)
            } else {
                choice = 0
                highScores.entries.isEmpty ? leave() : go(to: .scores)
            }
        case .scores: result == nil && match == nil ? go(to: .title) : leave()
        case .roof:
            guard ending.map({ $0.roof.age > 1.5 }) ?? false else { return }
            sound.play(.start)
            (isDark, isOnItsWay) = (true, true)
            after(0.3) { [self] in
                Task {
                    await stage.blocks?.build(maze: 1)
                    climb.goOn()
                    go(to: .maze)
                }
            }
        default: break
        }
    }

    /// The name is written.
    func finishName() {
        guard page == .name else { return }
        if let writer, let entry = entries[writer] {
            let name = highScores.name(entry, name)
            if !name.isEmpty { names[writer] = name }
            sound.play(.start)
            return write(from: writer + 1)
        }
        guard let entry = result?.entry else { return }
        UserDefaults.standard.set(highScores.name(entry, name), forKey: "name")
        highScores = kept.save(highScores, "scores")
        sound.play(.start)
        choice = 0
        go(to: .scores)
    }

    /// What there is to steer with. A game controller is only there because somebody wants to play with it.
    var hands: Hands {
        #if DEBUG
        if let wanted = UserDefaults.standard.string(forKey: "hands").flatMap(Hands.init) { return wanted }
        #endif
        if seats.pads > 0 { return .controller }
        #if os(macOS)
        return .keys
        #elseif os(tvOS)
        return controls.hasRing ? .ring : .pad
        #elseif os(visionOS)
        return .hand
        #else
        return .finger
        #endif
    }

    // MARK: Two players

    /// A phone or a tablet needs two controllers for that. On Apple TV the page says what is missing.
    var hasTwoPlayers: Bool {
        #if os(iOS)
        seats.isReady
        #elseif os(visionOS)
        false
        #else
        true
        #endif
    }

    /// The free part is free here too.
    private var lastMazeForTwo: Int { shop.isOpen ? Maze.count : Shop.free }

    private func turnWorld(by way: Int) {
        let worlds = (lastMazeForTwo + 2) / 3
        world = (world + way + worlds) % worlds
        sound.play(.tick, volume: 0.5)
    }

    /// A game controller has come or gone. Nobody should lose because of that.
    func meet(controllers count: Int) {
        guard count != seats.pads else { return }
        let chosen = choices.indices.contains(choice) ? choices[choice].kind : nil, isGone = count < seats.pads
        seats.pads = count
        if page == .two && !hasTwoPlayers && !isOnItsWay { go(to: .title) }
        choice = choices.firstIndex { $0.kind == chosen } ?? 0
        if match != nil { controls.light(seats) }
        if page == .duel || page == .maze && isGone { pause() }
    }

    private func start(_ mode: Match.Mode, maze: Int) {
        guard seats.isReady else { return sound.play(.late) }
        sound.play(.start)
        (isDark, isOnItsWay) = (true, true)
        scene += 1
        after(0.28) { [self] in
            counts = false
            banner = nil
            result = nil
            entries = [nil, nil]
            Task {
                if mode.hasHalves, second == nil {
                    let stage = Stage(.blue)
                    await stage.prepare(like: self.stage)
                    second = stage
                }
                // a controller may have gone in the meantime
                guard seats.isReady else { return showTitle() }
                let match = match(mode, maze: maze, on: [stage] + (mode.hasHalves ? [second].compactMap(\.self) : []))
                match.pad = { [weak self] in self?.seats.pad(of: $0) }
                match.isCurrent = { [weak self, weak match] in match != nil && self?.match === match }
                match.isDecided = { [weak self] in self?.enterScores() }
                match.isOver = { [weak self] in self?.win() }
                match.darken = { [weak self, weak match] isDark in
                    guard let self, let match, self.match === match else { return }
                    self.isDark = isDark
                    if !isDark { zone = BlockZone.number(of: match.maze) }
                }
                #if DEBUG
                if UserDefaults.standard.string(forKey: "duel") != nil {
                    match.pilot = Pilot()
                    // only one of them, or nobody
                    if let steered = UserDefaults.standard.string(forKey: "steered") { match.steered = [0, 1].filter { steered == ["green", "blue"][$0] } }
                }
                #endif
                self.match = match
                controls.light(seats)
                go(to: .duel)
                await match.enter()
                if isCovered, self.match === match { pause() }
            }
        }
    }

    private func match(_ mode: Match.Mode, maze: Int, on stages: [Stage]) -> Match {
        var seed = UInt64.random(in: 0...UInt64.max), mazes = [1, 1]
        #if DEBUG
        let wanted = UserDefaults.standard
        if let number = wanted.string(forKey: "seed").flatMap(UInt64.init) { seed = number }
        // for pictures, each of them can begin anywhere
        if wanted.string(forKey: "duel") != nil { mazes = [maze, wanted.integer(forKey: "other") > 0 ? wanted.integer(forKey: "other") : maze] }
        #endif
        if mode == .score {
            return Climbers(mazes: mazes, of: lastMazeForTwo, minute: Int(seed / 60 % 60), second: Int(seed % 60), stages: stages, sound: sound, controls: controls)
        }
        return Race(mode == .together ? .together : .apart, maze: maze, of: 1...lastMazeForTwo, seed: seed, stages: stages, sound: sound, controls: controls)
    }

    /// It is over. Who climbs for points can come on the list, as somebody who plays alone, but not on the leaderboards of Game
    /// Center: nobody knows which of the two is the one who is signed in there.
    private func enterScores() {
        guard let climbers = match as? Climbers else { return }
        let made = (0..<2).map { player in
            let (score, seconds) = climbers.result(of: player)
            return highScores.enter(score: score, seconds: seconds)
        }
        if made.contains(where: { $0 != nil }) { highScores = kept.save(highScores, "scores") }
        entries = made.map(onTheList)
    }

    /// The other player, or another device, may have pushed this one off the list again.
    private func onTheList(_ entry: HighScores.Entry.ID?) -> HighScores.Entry.ID? { entry.flatMap { highScores.rank($0) == nil ? nil : $0 } }

    private func win() {
        choice = 0
        go(to: .won)
    }

    /// The next one who is on the list writes a name, and then all of it can be seen.
    private func write(from player: Int) {
        writer = (player..<2).first { entries[$0] != nil }
        choice = 0
        guard let writer else { return finishMatch() }
        name = names[writer] == Match.names()[writer] ? "" : names[writer]
        go(to: .name)
    }

    /// Whoever has not written a name is on the list as green or blue.
    private func keepNames() {
        guard entries.contains(where: { $0 != nil }) else { return }
        for (player, entry) in entries.enumerated() {
            if let entry, highScores.entries.contains(where: { $0.id == entry && $0.name.isEmpty }) { highScores.name(entry, names[player]) }
        }
        highScores = kept.save(highScores, "scores")
    }

    private func finishMatch() {
        keepNames()
        writer = nil
        choice = 0
        entries.contains { $0 != nil } ? go(to: .scores) : leave()
    }

    private func leave() {
        (isDark, isOnItsWay) = (true, true)
        after(0.3) { [self] in showTitle() }
    }

    /// The app is in front again, or not any more.
    func isInFront(_ isInFront: Bool) {
        isCovered = !isInFront
        if isInFront { Task { await shop.comeBack() } }
        if isInFront {
            sound.wake()
            gameCenter.deliver()
            if page != .loading { meetOthers() }
        } else {
            pause()
            if page == .roof { keep() }
            kept.hurry()
            sound.sleep()
        }
    }

    // MARK: Climbs that stay

    /// Before the first apple there is nothing to lose.
    private var isWorthKeeping: Bool {
        let game = climb.game
        return counts && climb.phase != .over && !game.gameOver && (game.maze > 1 || game.stage > 1 || game.score > 0)
    }

    /// The climb as it is now, for another day or another device
    private func keep() {
        guard isWorthKeeping else { return }
        climbs.keep(climbID, climb, date: .now)
        climbs = kept.save(climbs, "climbs")
        keptAt = climbs.entry(climbID)?.date ?? keptAt
    }

    /// Other devices may have played while this one did not look.
    private func meetOthers() {
        let chosen = choices.indices.contains(choice) ? choices[choice].kind : nil
        highScores = kept.save(highScores, "scores")
        climbs = kept.save(climbs, "climbs")
        if let chosen, let place = choices.firstIndex(where: { $0.kind == chosen }) { choice = place } else { choice = 0 }
        if page == .climbs && climbs.open.isEmpty && !isOnItsWay { go(to: .title) }
        // this very climb went on somewhere else, so what is here is old
        if page == .paused || isAtTower, counts, let entry = climbs.entry(climbID), entry.date != keptAt {
            counts = false
            sound.duck(false)
            leave()
        }
    }

    // MARK: Every picture

    func frame(_ time: Double) {
        guard page != .loading, let blocks = stage.blocks else { return }
        now += time
        let time = Float(min(time, 0.1))
        let due = later.filter { $0.at <= now }
        later.removeAll { $0.at <= now }
        for next in due { next.what() }
        sound.frame(time)
        #if os(tvOS) || os(iOS)
        drawing.prepare(hasHalves: match?.mode.hasHalves == true, isDark: BlockZone.all[zone].isDark)
        drawing.picture(counts: !isDark && [.title, .maze, .duel].contains(page))
        for stage in [stage, second] { stage?.blocks?.hasShadows = drawing.detail.hasShadows }
        #endif

        let moves = page == .paused ? 0 : time
        if let match {
            match.frame(page == .paused ? 0 : Double(time))
            return stage.showTitle(false, seconds: 0)
        }
        switch sight.place {
        case .title: drawTitle(moves)
        case .maze:
            #if DEBUG
            if page == .maze { pilot?.steer(&climb) }
            #endif
            if ![.paused, .loading].contains(page) || climb.isPaused { climb.frame(now: now) }
            for news in climb.takeNews() { hear(news) }
            if hasArrived, page == .maze, climb.phase == .playing { arrive() }
            if sight.place == .maze { drawMaze(moves) } else { drawRoof(moves) }
        case .roof:
            // when the ending was asked for, there was no climb before it, and otherwise it waits in the first maze by now
            if climb.phase != .waiting || page == .maze {
                climb.frame(now: now)
                for news in climb.takeNews() { hear(news) }
            }
            if sight.place == .roof { drawRoof(moves) } else { drawMaze(moves) }
        }
        stage.bits?.draw(for: moves)
        #if os(visionOS)
        stage.fade(isDark, time)
        #endif
        stage.pops(moves)
        stage.showTitle(page == .title, seconds: sight.seconds)
        blocks.draw(sight, for: moves)
    }

    private func hear(_ news: Climb.News) {
        switch news {
        case .entered(let climbing): enter(climbing: climbing)
        case .swallowed(let cell, let points):
            sight.flash = 1
            sound.bite(10 - climb.game.apples)
            controls.rumble(0.55, sharp: 0.7, seconds: 0.05)
            let place = World.middle(cell) + Vector(0, 0.45, 0)
            stage.bits?.throwing(.red, 14, from: place, speed: 3.4, size: 0.13)
            stage.bits?.throwing(.green, 6, from: place, speed: 2.8, size: 0.11)
            stage.pop("+\(points)", at: place)
        case .appleCame: break
        case .tooLate:
            sound.play(.late)
            controls.rumble(0.4, sharp: 0.4, seconds: 0.22)
            say(Banner(text: "Too late", below: .said("Three more apples"), mood: .special, seconds: 1.3))
        case .hurry: sound.play(.tick)
        case .gateOpened:
            sound.play(.gate)
            controls.rumble(0.6, sharp: 0.2, seconds: 0.45)
            say(Banner(text: "The gate is open", seconds: 1.6))
        case .crashed:
            sight.crash = 1
            sound.play(.crash)
            controls.rumble(1, sharp: 0.6, seconds: 0.38)
            stage.bits?.throwing(.gold, 30, from: climb.trail.place(climb.trail.nose).at + Vector(0, 0.3, 0), speed: 5.5, size: 0.12)
            // the rules take the life a little later. After the last one it stays light: there is something to read.
            if climb.game.lives > 1 { after(0.34) { [self] in if page == .maze { isDark = climb.phase != .over } } }
        case .perfect(let points):
            sound.play(.perfect)
            say(Banner(text: "Perfect", below: .asItIs("+\(points)"), mood: .special, seconds: 1.6))
        case .climbing: sound.play(.climb)
        case .onTheRoof: enterRoof()
        case .over: finish()
        }
    }

    private func enter(climbing: Bool) {
        let maze = climb.game.maze, lower = Vector(0, -World.rise, World.next)
        if climbing { stage.bits?.move(by: lower) } else { stage.bits?.clear() }
        stage.blocks?.show(maze: maze, climbing: climbing)
        stage.rig.enter(climbing: climbing)
        Task { [blocks = stage.blocks] in await blocks?.build(maze: maze + 1) }
        keep()
        if counts { gameCenter.earn(Trophy.earned(maze: maze, stage: climb.game.stage)) }
        hasArrived = true
        sight = Sight(maze: maze)
        zone = BlockZone.number(of: maze)
        say(Banner(text: "Maze \(maze)", below: climb.game.stage > 1 ? .said("Stage \(climb.game.stage)") : nil, seconds: 1.5))
        isDark = false
        playTune()
        // the player went away while it was dark
        if isCovered { pause() }
    }

    // MARK: The rest of the tower

    /// Only here, and never in the middle of a maze: nobody who has paid should be stopped because Apple is slow to say so.
    private func arrive() {
        hasArrived = false
        if !isDemo, !shop.isOpen(maze: climb.game.maze) { stopAtTower() }
    }

    /// The snake has come up, and sees where it could go on.
    private func stopAtTower() {
        climb.pause()
        banner = nil
        keep()
        sound.duck(true)
        showTower(for: nil)
    }

    private func showTower(for climb: UUID?) {
        wanted = climb
        choice = 0
        shop.forget()
        go(to: .tower)
        // the first time the shop may not have answered
        if shop.price == nil { Task { await shop.enter() } }
    }

    private func towerOpened() {
        guard page == .tower else {
            // the line for it is gone from the title, and the cursor may have been there
            choice = min(choice, max(0, choices.count - 1))
            return
        }
        sound.play(.gate)
        if isAtTower {
            // the hands have been somewhere else
            sound.duck(false)
            go(to: .maze)
            return say(Banner(text: "The way is free", below: .said("Steer to go on")))
        }
        choice = 0
        go(to: .title)
        if let wanted { goOn(with: wanted) }
    }

    private func say(_ banner: Banner) {
        var banner = banner
        banner.id = (self.banner?.id ?? 0) + 1
        self.banner = banner
        guard let seconds = banner.seconds else { return }
        after(seconds) { [self] in
            if self.banner?.id == banner.id { self.banner?.seconds = 0 }
        }
    }

    /// Every part of the way up has a tune of its own.
    private func playTune() { sound.play([.maze, .paused].contains(page) ? .of(maze: climb.game.maze) : .title) }

    private func finish() {
        guard !isDemo else { return leave() }
        let score = climb.game.score, seconds = Int(climb.played)
        if counts {
            climbs.end(climbID, climb, date: .now)
            climbs = kept.save(climbs, "climbs")
            gameCenter.submit(score)
        }
        // on the list at once, as the app may be closed before the player has read it
        let made = highScores.enter(score: score, seconds: seconds)
        if made != nil { highScores = kept.save(highScores, "scores") }
        isDark = false
        sound.play(.over)
        say(Banner(text: "Game over", below: .said("Score \(String(score))"), mood: .bad))
        after(2.6) { [self] in
            let entry = onTheList(made)
            result = Result(score: score, seconds: seconds, entry: entry, rank: entry.flatMap(highScores.rank))
            banner = nil
            if entry != nil { sound.play(.perfect) }
            sound.play(.title)
            go(to: .result)
        }
    }

    // MARK: The roof

    private func enterRoof() {
        ending = Ending(on: stage)
        roofWords = 0
        sight = Sight(place: .roof)
        banner = nil
        sound.play(.title)
        go(to: .roof)
        keep()
        if counts { gameCenter.earn(Trophy.earned(maze: Maze.count, stage: climb.game.stage, isOnTheRoof: true)) }
    }

    private func drawRoof(_ time: Float) {
        guard var ending else { return }
        if ending.draw(&sight, on: stage, for: time) {
            sound.play(.perfect)
            controls.rumble(0.5, sharp: 0.5, seconds: 0.3)
        }
        if ending.words != roofWords { roofWords = ending.words }
        self.ending = ending
    }

    // MARK: The title and the maze

    private func drawTitle(_ time: Float) {
        wanderer.stay(in: stage.meadow)
        wanderer.frame(time)
        let trail = wanderer.trail
        sight.seconds += time
        sight.way = trail
        sight.nose = trail.nose
        sight.end = trail.end
        sight.first = -1
        sight.lightBelow = max(0, 1 - sight.seconds / 2)
        sight.exit = 1
        sight.baits = wanderer.apples.map { Sight.Bait(id: $0.id, at: World.middle($0.cell), age: wanderer.seconds - $0.born) }
        stage.see(Camera.title(seconds: sight.seconds, aspect: stage.rig.aspect, menu: stage.menuTop))
    }

    private func drawMaze(_ time: Float) {
        #if DEBUG
        let exitIsOpen = climb.exitIsOpen || UserDefaults.standard.string(forKey: "page") == "gate"
        #else
        let exitIsOpen = climb.exitIsOpen
        #endif
        sight.follow(climb, exitIsOpen: exitIsOpen, for: time)
        stage.follow(climb, sight, looking: controls.looking, seconds: Float(now.truncatingRemainder(dividingBy: 1000)), for: time)

        let trail = climb.trail, game = climb.game, now = Numbers(climb)
        if now != numbers { numbers = now }
        let map = stage.rig.mode == .tower ? nil : Map(
            maze: game.maze, snake: (trail.tail...max(trail.tail, trail.head)).map(trail.cell), apples: climb.apples.filter { !$0.isEaten }.map(\.cell),
            gateIsOpen: climb.exitIsOpen)
        if map != self.map { self.map = map }
    }

    // MARK: For pictures

    #if DEBUG
    /// For a picture of the screen nothing moves but what the painter wants.
    @ObservationIgnored var isPosed = false

    /// Goes on with this climb from where it is, and the pilot steers.
    func pose(_ climb: Climb, _ pilot: Pilot, at now: Double) async {
        let maze = climb.game.maze
        pose(at: now)
        (self.climb, self.pilot) = (climb, pilot)
        await stage.blocks?.build(maze: maze)
        await stage.blocks?.build(maze: maze + 1)
        sight = Sight(maze: maze)
        stage.blocks?.show(maze: maze, climbing: false)
        stage.rig.enter(climbing: false)
        zone = BlockZone.number(of: maze)
        numbers = Numbers(climb)
        go(to: .maze)
        isDark = false
    }

    /// The title, when the snake there has gone its way for so long
    func pose(_ wanderer: Wanderer) async {
        pose(at: now)
        showTitle()
        await stage.blocks?.build(maze: 1)
        stage.blocks?.show(maze: 1, climbing: false)
        isDark = false
        self.wanderer = wanderer
        sight.seconds = wanderer.seconds
    }

    func poseOnRoof() async {
        pose(at: now)
        climb = Climb(minute: 0, second: 0)
        await stage.blocks?.build(maze: Maze.count)
        await stage.blocks?.build(maze: Maze.count + 1)
        stage.blocks?.show(maze: Maze.count, climbing: false)
        zone = BlockZone.number(of: Maze.count)
        enterRoof()
        ending?.begin = stage.rig.shot
        isDark = false
    }

    func pose(duel mode: Match.Mode, maze: Int) {
        pose(at: now)
        start(mode, maze: maze)
    }

    /// Nothing of what was there before
    private func pose(at now: Double) {
        self.now = now
        later = []
        (match, banner, ending, result, counts, isDemo) = (nil, nil, nil, nil, false, false)
        stage.bits?.clear()
        scene += 1
    }

    /// Goes to a page that otherwise takes a game to see, with a list that is made up.
    private func show(_ page: String) {
        switch page {
        case "pause": after(3) { [self] in pause() }
        case "ring": after(3) { [self] in hint() }
        case "two":
            after(0.5) { [self] in
                take(.two)
                choice = UserDefaults.standard.integer(forKey: "choice")
            }
        case "won", "names", "list":
            // two who have had enough after a while
            after(20) { [self] in
                pause()
                take(.end)
            }
            after(25) { [self] in
                if page == "names" { take(.names) }
                if page == "list" { take(.back) }
            }
        case "help": after(1) { [self] in take(.help) }
        case "privacy": after(1) { [self] in go(to: .privacy) }
        case "tower": after(1) { [self] in sight.place == .maze ? stopAtTower() : showTower(for: nil) }
        case "saved", "climbs", "goon":
            after(0.2) { [self] in
                climbs = SavedClimbs()
                for (i, maze) in (page == "climbs" ? [3, 22, 14] : [14]).enumerated() {
                    var climb = Climb(minute: 1, second: 2, maze: maze)
                    for frame in 0..<200 { climb.frame(now: Double(frame) / 60) }
                    climbs.keep(UUID(), climb, date: .now + Double(i))
                }
                choice = 0
                if page == "climbs" { go(to: .climbs) }
                if page == "goon" { take(.climb(climbs.open[0].id)) }
            }
        case "scores", "result", "name":
            var scores = HighScores()
            for (name, score, seconds) in [("Jonas", 48210, 1511), ("Claude", 36480, 1262), ("Eve", 21925, 903), ("Adam", 9640, 512), ("Newton", 4125, 260)] {
                if let id = scores.enter(score: score, seconds: seconds) { scores.name(id, name) }
            }
            let entry = scores.enter(score: 23480, seconds: 845)
            highScores = scores
            result = Result(score: 23480, seconds: 845, entry: entry, rank: entry.flatMap(scores.rank))
            after(1) { [self] in go(to: page == "scores" ? .scores : page == "name" ? .name : .result) }
        case "roof":
            Task {
                await stage.blocks?.build(maze: Maze.count)
                await stage.blocks?.build(maze: Maze.count + 1)
                stage.blocks?.show(maze: Maze.count, climbing: false)
                enterRoof()
                ending?.begin = stage.rig.shot
                isDark = false
            }
        default: break
        }
    }
    #endif
}

extension Play.Numbers {
    init(_ climb: Climb) {
        let game = climb.game
        self.init(
            score: game.score, lives: game.lives, stage: game.stage, maze: game.maze, apples: game.apples, extra: game.extra,
            time: min(1, Double(game.timer) / 70), gateIsOpen: climb.exitIsOpen)
    }
}
