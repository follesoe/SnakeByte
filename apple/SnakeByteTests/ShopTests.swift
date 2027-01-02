import Foundation
import SnakeByteKit
import StoreKit
import StoreKitTest
import Testing
@testable import SnakeByte

/// Real purchases, in a shop that only exists on this device. Nobody pays, and no account is needed.
@Suite(.serialized) struct ShopTests {
    let store: SKTestSession

    init() async throws {
        store = try SKTestSession(configurationFileNamed: "SnakeByte")
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
        store.storefront = "NOR"
        store.locale = Locale(identifier: "nb_NO")
        // news about the purchases of the test before may still be on its way
        try await Task.sleep(for: .milliseconds(500))
    }

    /// Something that comes through the App Store takes a moment.
    func soon(_ what: () -> Bool) async throws -> Bool {
        for _ in 0..<200 {
            if what() { return true }
            try await Task.sleep(for: .milliseconds(50))
        }
        return false
    }

    /// The player comes back every half second, as the test shop needs longer when the computer is busy.
    func comesBack(_ shop: Shop, until what: () -> Bool) async throws -> Bool {
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(500))
            await shop.comeBack()
            if what() { return true }
        }
        return false
    }

    @Test("Without a shop, the whole tower is open") func noShop() async {
        let shop = Shop(isThere: false)
        await shop.enter()
        #expect(shop.isOpen && shop.isOpen(maze: 30) && shop.price == nil)
    }

    @Test("Six mazes are free, one purchase opens the rest, and stays") func buying() async throws {
        let shop = Shop(isThere: true)
        var opened = 0
        shop.hasOpened = { opened += 1 }
        await shop.enter()
        #expect(!shop.isOpen && shop.isOpen(maze: 6) && !shop.isOpen(maze: 7))
        #expect(shop.price?.contains("49") == true && shop.price?.contains("kr") == true)
        await shop.buy()
        #expect(shop.isOpen && shop.isOpen(maze: 30) && opened == 1 && shop.words == nil && !shop.isBusy)
        // the app starts again
        let again = Shop(isThere: true)
        await again.enter()
        #expect(again.isOpen)
    }

    @Test("Money that is given back closes the gate") func refund() async throws {
        let shop = Shop(isThere: true)
        await shop.enter()
        await shop.buy()
        #expect(shop.isOpen)
        // the test shop forgets to tell about it when it comes in the same moment
        try await Task.sleep(for: .seconds(1))
        try store.refundTransaction(identifier: #require(store.allTransactions().first).identifier)
        #expect(try await soon { !shop.isOpen })
    }

    @Test("What happened while the player was away counts when they come back") func away() async throws {
        // it has not entered, so it hears nothing by itself
        let shop = Shop(isThere: true)
        await shop.comeBack()
        #expect(!shop.isOpen)
        try await store.buyProduct(identifier: Shop.tower)
        #expect(try await comesBack(shop) { shop.isOpen })
        try store.refundTransaction(identifier: #require(store.allTransactions().first).identifier)
        #expect(try await comesBack(shop) { !shop.isOpen })
    }

    @Test("An old answer never closes what was just bought") func oldAnswer() async throws {
        let shop = Shop(isThere: true)
        await shop.enter()
        for _ in 0..<5 {
            store.clearTransactions()
            try await Task.sleep(for: .milliseconds(300))
            await shop.comeBack()
            #expect(!shop.isOpen)
            // many questions are on their way when the news comes
            let asking = Task { for _ in 0..<40 { await shop.comeBack() } }
            try await store.buyProduct(identifier: Shop.tower)
            #expect(try await soon { shop.isOpen })
            var closed = 0
            for _ in 0..<60 { if !shop.isOpen { closed += 1 }; try await Task.sleep(for: .milliseconds(5)) }
            await asking.value
            #expect(closed == 0 && shop.isOpen)
        }
    }

    @Test("A child asks, and a parent allows it later") func asking() async throws {
        store.askToBuyEnabled = true
        let shop = Shop(isThere: true)
        var opened = 0
        shop.hasOpened = { opened += 1 }
        await shop.enter()
        await shop.buy()
        #expect(!shop.isOpen && shop.words == "Now somebody has to allow it")
        try store.approveAskToBuyTransaction(identifier: #require(store.allTransactions().first).identifier)
        #expect(try await soon { shop.isOpen } && opened == 1 && shop.words == nil)
    }

    @Test("Restoring finds what was bought, and says so when there is nothing") func restoring() async throws {
        let shop = Shop(isThere: true)
        await shop.enter()
        await shop.restore()
        #expect(!shop.isOpen && shop.words == "Nothing was bought yet")
        try await store.buyProduct(identifier: Shop.tower)
        await shop.restore()
        #expect(shop.isOpen && shop.words == nil)
    }

    @Test("When something goes wrong, the player hears about it and can try again") func trouble() async throws {
        let shop = Shop(isThere: true)
        await shop.enter()
        try await store.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .purchase)
        await shop.buy()
        #expect(!shop.isOpen)
        #expect(shop.words == "That did not work")
        #expect(!shop.isBusy)
        #if !os(macOS)
        // the test shop of the Mac does not know this one
        try await store.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        await shop.buy()
        #expect(!shop.isOpen && shop.words == nil)
        #endif
        try await store.setSimulatedError(nil, forAPI: .purchase)
        await shop.buy()
        #expect(shop.isOpen)
    }

    @Test("Without a network the shop does not answer, and later it does") func noNetwork() async throws {
        try await store.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let shop = Shop(isThere: true)
        await shop.enter()
        #expect(!shop.isOpen && shop.price == nil)
        await shop.buy()
        #expect(shop.words == "The shop does not answer")
        try await store.setSimulatedError(nil, forAPI: .loadProducts)
        await shop.buy()
        #expect(shop.isOpen && shop.price != nil)
    }
}

/// The game around it, without a window: the pictures are only counted.
@Suite(.serialized) struct TowerTests {
    let store: SKTestSession

    init() async throws {
        store = try SKTestSession(configurationFileNamed: "SnakeByte")
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
        UserDefaults.standard.setVolatileDomain(["silent": "YES", "drawer": "test-\(UUID())-", "maze": "7", "counts": "YES"], forName: UserDefaults.argumentDomain)
        try await Task.sleep(for: .milliseconds(500))
    }

    func play(_ play: Play, until what: () -> Bool) async throws -> Bool {
        for i in 0..<4000 {
            if what() { return true }
            play.frame(1 / 60)
            if i % 4 == 0 { try await Task.sleep(for: .milliseconds(4)) }
        }
        return false
    }

    @Test("The climb stops at maze 7, waits, and goes on where it was after the purchase") func tower() async throws {
        let shop = Shop(isThere: true), game = Play(shop: shop)
        await game.load()
        #expect(try await play(game) { game.page == .tower })
        #expect(game.isAtTower && game.choices.map(\.kind) == [.buy, .restore, .later, .end])
        // it is safe already
        let climb = try #require(game.climbs.open.first)
        #expect(climb.maze == 7)
        // nothing moves on
        for _ in 0..<120 { game.frame(1 / 60) }
        #expect(game.page == .tower)
        game.take(.buy)
        #expect(try await play(game) { game.page == .maze })
        #expect(game.numbers.maze == 7 && game.banner?.below == .said("Steer to go on"))
        for _ in 0..<60 { game.frame(1 / 60) }
        game.press(.up)
        #expect(game.banner == nil)
        // and now it crawls, and nobody stops it
        #expect(try await play(game) { game.page != .maze } == false || game.page == .result)
    }

    @Test("As long as the App Store says nothing, the button has no price and no empty place for one") func silence() async throws {
        try await store.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let shop = Shop(isThere: true), game = Play(shop: shop)
        await game.load()
        #expect(try await play(game) { game.page == .tower })
        #expect(game.choices.first?.kind == .buy && game.choices.first?.value == nil)
        try await store.setSimulatedError(nil, forAPI: .loadProducts)
        await shop.enter()
        #expect(game.choices.first?.value?.text().contains("49") == true)
    }

    @Test("What was put aside at maze 7 leads to the shop, and from there into the maze") func later() async throws {
        let shop = Shop(isThere: true), game = Play(shop: shop)
        await game.load()
        #expect(try await play(game) { game.page == .tower })
        game.take(.later)
        #expect(try await play(game) { game.page == .title })
        #expect(game.choices.contains { $0.kind == .tower && $0.value?.text().contains("49") == true })
        let id = try #require(game.climbs.open.first).id
        #expect(try await play(game) { !game.isDark })
        game.take(.climb(id))
        #expect(game.page == .tower && !game.isAtTower && game.choices.map(\.kind) == [.buy, .restore, .back])
        game.take(.back)
        #expect(game.page == .title)
        game.take(.climb(id))
        game.take(.buy)
        #expect(try await play(game) { game.page == .maze })
        #expect(game.numbers.maze == 7 && !game.choices.contains { $0.kind == .tower })
    }
}
