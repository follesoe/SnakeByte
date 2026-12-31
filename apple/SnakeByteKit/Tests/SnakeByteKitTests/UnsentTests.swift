import Foundation
import Testing
@testable import SnakeByteKit

@Suite struct UnsentTests {
    /// A Monday, and the hours after its midnight
    private func monday(_ hours: Double) -> Date { Date(timeIntervalSince1970: 1_801_440_000 + hours * 3600) }

    @Test("The best score stays, and the best one of this week") func best() {
        var unsent = Unsent()
        for (points, hours) in [(500, -30.0), (900, -20), (700, -10), (300, 1), (400, 2), (200, 3)] { unsent.add(points, of: "a", at: monday(hours)) }
        #expect(unsent.scores(of: "a").map(\.points) == [900, 400])
        #expect(unsent.scores(of: "a").map { $0.isOfThisWeek(at: monday(4)) } == [false, true])
        unsent.add(1000, of: "a", at: monday(5))
        #expect(unsent.scores(of: "a").map(\.points) == [1000])
    }

    @Test("A week goes from Monday to Sunday, at the time of Greenwich") func week() {
        var unsent = Unsent()
        unsent.add(1, of: "a", at: monday(0.1))
        let score = unsent.scores(of: "a")[0]
        #expect(score.isOfThisWeek(at: monday(1)) && score.isOfThisWeek(at: monday(167)) && !score.isOfThisWeek(at: monday(169)))
        unsent.add(2, of: "b", at: monday(-0.1))
        #expect(!unsent.scores(of: "b")[0].isOfThisWeek(at: monday(1)))
    }

    @Test("Nobody gets the scores of somebody else, but who signs in has played before that") func players() throws {
        var unsent = Unsent()
        unsent.add(10, of: nil, at: monday(1))
        #expect(unsent.scores(of: "a").isEmpty)
        unsent.belong(to: "a")
        unsent.belong(to: "b")
        unsent.add(20, of: "b", at: monday(2))
        #expect(unsent.scores(of: "a").map(\.points) == [10] && unsent.scores(of: "b").map(\.points) == [20])
        // from the file after a restart, and gone once it has arrived
        var again = try JSONDecoder().decode(Unsent.self, from: JSONEncoder().encode(unsent))
        #expect(again == unsent)
        again.remove(again.scores(of: "a")[0])
        #expect(again.scores(of: "a").isEmpty && again.scores(of: "b").count == 1)
    }
}
