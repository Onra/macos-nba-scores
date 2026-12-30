import Foundation
import NBAKit
import Testing
@testable import SoccerKit

@Suite struct SoccerComparisonTests {
    @Test func twoPlayers() throws {
        var a = SoccerPlayer(id: "1", bio: try fixture("player"), gamelog: try fixture("gamelog"), season: 2026)
        var b = a
        b.country = "Norway"
        let goals = try #require(a.labels.firstIndex(of: "G"))
        let cards = try #require(a.labels.firstIndex(of: "YC"))
        a.totals[goals] = "8"; b.totals[goals] = "6"
        a.totals[cards] = "2"; b.totals[cards] = "1"
        let comparison = Comparison(a, b, names: ["G": "Goals", "YC": "Yellow cards"], season: "Champions League 2026-27")
        #expect(comparison.sections.map(\.title) == ["Profile", "Champions League 2026-27"])
        let season = comparison.sections[1]
        #expect(season.rows[0].label == "Matches")
        #expect(season.rows[0].lead == 0)
        #expect(season.rows.first { $0.label == "Goals" }?.lead == -1)
        // A card is better not had.
        #expect(season.rows.first { $0.label == "Yellow cards" }?.lead == 1)
        // Without a match of either, the season says nothing.
        a.matches = []; b.matches = []
        #expect(Comparison(a, b, names: [:], season: "Champions League 2026-27").sections.map(\.title) == ["Profile"])
    }
}
