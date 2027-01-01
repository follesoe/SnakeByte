import Observation
import StoreKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The first part of the tower is free. One purchase opens the rest, for good and on all devices of the player.
///
/// Whoever builds the game from its source has all of it. Only the app for the App Store has a shop, see the readme.
@MainActor @Observable final class Shop {
    static let tower = "no.follesoe.snakesummit.tower"
    /// The mazes that everybody can play
    static let free = 6

    static var isThere: Bool {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "shop") != nil { return true }
        #endif
        return Bundle.main.object(forInfoDictionaryKey: "SnakeByteShop") as? String == "YES"
    }

    /// Until Apple has answered, nobody is kept out: they may have paid.
    private(set) var isOpen = true
    /// As the App Store writes it where the player lives
    private(set) var price: String?
    /// Something that the player should know
    private(set) var words: LocalizedStringResource?
    /// A question of the App Store stands in front of the game.
    private(set) var isBusy = false
    /// The rest of the tower has just been opened.
    @ObservationIgnored var hasOpened: () -> Void = {}

    @ObservationIgnored private let isThere: Bool
    @ObservationIgnored private var product: Product?
    @ObservationIgnored private var news: Task<Void, Never>?
    /// How often Apple has told what the player has
    @ObservationIgnored private var answers = 0

    init(isThere: Bool = Shop.isThere) {
        self.isThere = isThere
    }

    deinit { news?.cancel() }

    func isOpen(maze: Int) -> Bool { isOpen || maze <= Shop.free }

    /// Asks what the player has, and listens from now on: a purchase may also come from another device, from a parent who allows
    /// it a day later, or be given back.
    func enter() async {
        guard isThere else { return }
        #if DEBUG
        if isPretending {
            isOpen = false
            price = UserDefaults.standard.string(forKey: "price") ?? "49 kr"
            return
        }
        #endif
        if news == nil {
            news = Task { [weak self] in
                for await update in Transaction.updates {
                    guard case .verified(let transaction) = update else { continue }
                    if transaction.productID == Shop.tower { await self?.believe(transaction) }
                    await transaction.finish()
                }
            }
        }
        await look()
        await fetch()
    }

    /// The player was away, and may have bought or given back something in the meantime.
    func comeBack() async {
        // not while the App Store asks: its answer is newer
        guard isThere, !isBusy else { return }
        #if DEBUG
        if isPretending { return }
        #endif
        await look()
    }

    func buy() async {
        await ask { [self] in
            #if DEBUG
            if isPretending { return set(open: true) }
            #endif
            await fetch()
            guard let product else { return words = "The shop does not answer" }
            switch try await purchase(product) {
            case .success(.verified(let transaction)):
                await transaction.finish()
                set(open: true)
            case .success(.unverified): words = "That did not work"
            case .pending: words = "Now somebody has to allow it"
            case .userCancelled: break
            @unknown default: break
            }
        }
    }

    /// Apple finds what the player has bought by itself. This is for when it does not.
    func restore() async {
        await ask { [self] in
            try await AppStore.sync()
            await look()
            if !isOpen { words = "Nothing was bought yet" }
        }
    }

    /// The words are only about what was asked last.
    func forget() { words = nil }

    private func ask(_ what: () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        words = nil
        defer { isBusy = false }
        do {
            try await what()
        } catch StoreKitError.userCancelled {
        } catch {
            words = "That did not work"
        }
    }

    private func look() async {
        let before = answers
        if case .verified(let last)? = await Transaction.latest(for: Shop.tower) {
            await believe(last)
        } else if answers == before {
            // nothing was bought, and no purchase has come while Apple was thinking about it
            set(open: false)
        }
    }

    /// The newest transaction says it best. The list of what the player may use changes later, and on a Mac it can stay empty.
    private func believe(_ newest: Transaction) async {
        var hasIt = newest.revocationDate == nil
        if !hasIt {
            // what the family no longer shares may still be the player's own
            for await one in Transaction.currentEntitlements(for: Shop.tower) {
                if case .verified(let other) = one, other.id != newest.id, other.revocationDate == nil { hasIt = true }
            }
        }
        set(open: hasIt)
    }

    private func fetch() async {
        guard product == nil else { return }
        product = try? await Product.products(for: [Shop.tower]).first
        price = product?.displayPrice
    }

    private func set(open: Bool) {
        answers += 1
        let isNew = open && !isOpen
        isOpen = open
        if isNew {
            words = nil
            hasOpened()
        }
    }

    /// The question of the App Store belongs to a window.
    private func purchase(_ product: Product) async throws -> Product.PurchaseResult {
        #if os(macOS)
        if let window = NSApp.mainWindow ?? NSApp.windows.first { return try await product.purchase(confirmIn: window) }
        #else
        let scenes = UIApplication.shared.connectedScenes
        if let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first { return try await product.purchase(confirmIn: scene) }
        #endif
        throw StoreKitError.unknown
    }

    #if DEBUG
    /// To see the pages without a shop
    private var isPretending: Bool { UserDefaults.standard.string(forKey: "shop") == "pretend" }
    #endif
}
