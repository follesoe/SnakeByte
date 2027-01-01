import GameKit
import Observation
import SnakeByteKit

/// Leaderboards, achievements and challenges. They are described in SnakeByte.gamekit, and have the same names here. Without
/// Game Center nothing is missing but them: the game has its own list.
@MainActor @Observable final class GameCenter {
    private(set) var isIn = false

    /// Game Center may ask the player something, but not in the middle of a maze.
    @ObservationIgnored var mayAsk = false { didSet { if mayAsk { ask() } } }

    private static let prefix = "no.follesoe.snakesummit."
    @ObservationIgnored private var player: String?
    /// What it has already, once it has said so
    @ObservationIgnored private var known: Set<Trophy>?
    @ObservationIgnored private var isLearning = false
    @ObservationIgnored private var earned: Set<Trophy> = []
    @ObservationIgnored private var unsent: Unsent = Kept.here("unsent") ?? Unsent() { didSet { Kept.keepHere(unsent, "unsent") } }
    @ObservationIgnored private var isDelivering = false

    #if os(macOS)
    @ObservationIgnored private var question: NSViewController?
    #else
    @ObservationIgnored private var question: UIViewController?
    #endif

    /// Only the system itself can start one on the others. The scores count everywhere.
    static var hasChallenges: Bool {
        #if os(iOS) || os(macOS)
        true
        #else
        false
        #endif
    }

    func enter() {
        #if DEBUG
        // to see the pages
        if UserDefaults.standard.bool(forKey: "pretend") { isIn = true }
        #endif
        guard Online.isOn else { return }
        GKLocalPlayer.local.authenticateHandler = { [weak self] question, _ in
            MainActor.assumeIsolated {
                self?.question = question
                self?.meet(GKLocalPlayer.local.isAuthenticated ? GKLocalPlayer.local.gamePlayerID : nil)
                self?.ask()
            }
        }
    }

    private func ask() {
        guard mayAsk, let question else { return }
        #if os(macOS)
        guard let question = question as? NSViewController & GKViewController, let window else { return }
        let dialog = GKDialogController.shared()
        dialog.parentWindow = window
        dialog.present(question)
        #else
        guard let root, root.presentedViewController == nil else { return }
        root.present(question, animated: true)
        #endif
        self.question = nil
    }

    /// Something of Game Center stands in front of the game. A controller would still reach what is behind it.
    var isInFront: Bool {
        guard Online.isOn else { return false }
        #if os(macOS)
        return GKAccessPoint.shared.isPresentingGameCenter || window?.attachedSheet != nil
        #else
        return GKAccessPoint.shared.isPresentingGameCenter || root?.presentedViewController != nil
        #endif
    }

    #if os(macOS)
    private var window: NSWindow? { NSApp.mainWindow ?? NSApp.windows.first }
    #else
    private var root: UIViewController? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
    }
    #endif

    /// Somebody is signed in, or nobody.
    func meet(_ newcomer: String?) {
        isIn = newcomer != nil
        guard let newcomer else { return }
        if player != newcomer {
            // the achievements of somebody else are not theirs
            if player != nil { earned = [] }
            player = newcomer
            known = nil
            learn()
        }
        unsent.belong(to: newcomer)
        deliver()
    }

    /// Asks what the player has already. Without a network there is no answer, and then `earn` asks again.
    private func learn() {
        guard isIn, known == nil, !isLearning else { return }
        isLearning = true
        Task {
            let asked = player, all = try? await load()
            isLearning = false
            // somebody else is there by now
            guard asked == player else { return learn() }
            guard let all else { return }
            known = Set(all.filter(\.isCompleted).compactMap { Trophy(rawValue: String($0.identifier.dropFirst(Self.prefix.count))) })
            report()
        }
    }

    // The tests have a Game Center of their own.
    @ObservationIgnored var load: () async throws -> [GKAchievement] = { try await GKAchievement.loadAchievements() }
    @ObservationIgnored var send: ([GKAchievement]) async throws -> Void = { try await GKAchievement.report($0) }
    @ObservationIgnored var post: (Int, [String]) async throws -> Void = {
        try await GKLeaderboard.submitScore($0, context: 0, player: GKLocalPlayer.local, leaderboardIDs: $1)
    }

    // MARK: What the player has done

    func submit(_ score: Int) {
        guard score > 0 else { return }
        unsent.add(score, of: player, at: .now)
        deliver()
    }

    /// Sends the scores that have not arrived yet. One that does not get there stays, and comes after the next game, or when the player
    /// signs in or comes back.
    func deliver() {
        guard isIn, !isDelivering else { return }
        isDelivering = true
        Task {
            var tried: [Unsent.Score] = []
            while isIn, let player, let score = unsent.scores(of: player).first(where: { !tried.contains($0) }) {
                tried.append(score)
                let boards = score.isOfThisWeek(at: .now) ? ["best", "week"] : ["best"]
                do { try await post(score.points, boards.map { Self.prefix + $0 }) } catch { continue }
                unsent.remove(score)
            }
            isDelivering = false
        }
    }

    /// All of them are said again in every maze, so that one which did not arrive comes later.
    func earn(_ trophies: Set<Trophy>) {
        earned.formUnion(trophies)
        known == nil ? learn() : report()
    }

    private func report() {
        guard isIn, let known else { return }
        let new = earned.subtracting(known)
        guard !new.isEmpty else { return }
        self.known = known.union(new)
        let achievements = new.map { trophy in
            let achievement = GKAchievement(identifier: Self.prefix + trophy.rawValue)
            achievement.percentComplete = 100
            achievement.showsCompletionBanner = true
            return achievement
        }
        Task {
            do { try await send(achievements) } catch { self.known?.subtract(new) }
        }
    }

    // MARK: What it can show

    func showBoards() {
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }

    func challenge() {
        #if os(iOS) || os(macOS)
        GKAccessPoint.shared.trigger(challengeDefinitionID: Self.prefix + "climb") {}
        #endif
    }
}
