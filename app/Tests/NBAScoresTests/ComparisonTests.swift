import Foundation
import Testing
@testable import NBAKit

@Suite struct ComparisonTests {
    @Test func aFigureAsANumber() {
        #expect(Comparison.number("1,042") == 1042)
        #expect(Comparison.number(".281") == 0.281)
        #expect(Comparison.number("66.0%") == 66)
        #expect(Comparison.number("-3") == -3)
        #expect(Comparison.number("+12") == 12)
        #expect(Comparison.number("21:30") == 21.5)
        // Two figures in one, or none.
        #expect(Comparison.number("6.4-15.2") == nil)
        #expect(Comparison.number("16-6-0") == nil)
        #expect(Comparison.number("--") == nil)
        #expect(Comparison.number("Guard") == nil)
        #expect(Comparison.number("") == nil)
    }

    @Test func whoHasTheBetterOfAFigure() {
        let points = Comparison.Row("PTS", "31.9", "23.5")
        #expect(points.lead == -1)
        #expect(abs((points.share ?? 0) - 31.9 / 55.4) < 0.0001)
        #expect(Comparison.Row("TO", "2.3", "3.6", rule: .lower).lead == -1)
        #expect(Comparison.Row("TO", "3.6", "2.3", rule: .lower).lead == 1)
        #expect(Comparison.Row("AST", "7.6", "7.6").lead == 0)
        // What is not compared, and what one of the two does not have.
        let age = Comparison.Row("Age", "22", "31", rule: .none)
        #expect(age.lead == 0)
        #expect(age.share == nil)
        let missing = Comparison.Row("QBR", "59.3", "")
        #expect(missing.lead == 0)
        #expect(missing.right == "–")
        #expect(Comparison.Row("WAR", "--", "-").left == "–")
        // A figure below zero has no part of a bar.
        let plusMinus = Comparison.Row("+/-", "-4", "12")
        #expect(plusMinus.lead == 1)
        #expect(plusMinus.share == nil)
    }

    @Test func aSectionCountsWhoLeads() {
        let section = Comparison.Section("Season", [
            .init("PTS", "31.9", "23.5"), .init("AST", "2.9", "8.9"), .init("REB", "12.7", "9.9"),
            .init("YDS", "10", "12"), .init("YDS", "3", "1"), .init("WAR", "", "--"),
        ])
        // A row that says nothing of either is left out; two rows of the same name are told apart.
        #expect(section.rows.count == 5)
        #expect(Set(section.rows.map(\.id)).count == 5)
        #expect(section.tally == (3, 2))
        let whole = Comparison([section, Comparison.Section("Playoffs", [])])
        #expect(whole.sections.count == 1)
        #expect(whole.tally == (3, 2))
    }

    @Test func theAwardsOfBoth() {
        let rows = Comparison.awards([("MVP", 1), ("All-Star", 3)], [("All-Star", 7), ("Finals MVP", 1)])
        #expect(rows.map(\.label) == ["MVP", "All-Star", "Finals MVP"])
        #expect(rows.map(\.left) == ["1", "3", "–"])
        #expect(rows.map(\.right) == ["–", "7", "1"])
        #expect(rows.map(\.lead) == [-1, 1, 1])
    }

    @Test func whatTheyArePaid() {
        #expect(Comparison.pay(nil, nil, leftNow: 0, rightNow: 0).isEmpty)
        let rows = Comparison.pay(Earnings(earned: 45_200_000, toCome: 262_300_000), Earnings(earned: 328_600_000, toCome: 97_900_000),
                                  leftNow: 16_900_000, rightNow: 59_000_000)
        #expect(rows.map(\.left) == ["$16.9M", "$45.2M", "$262.3M", "$307.5M"])
        #expect(rows.map(\.lead) == [1, 1, -1, 1])
    }

    @Test func twoNBAPlayers() throws {
        var a = PlayerCard(), b = PlayerCard()
        a.name = "A"; a.position = "Forward"; a.age = 22; a.status = "Active"; a.statsTitle = "2026-27 regular season"
        b.name = "B"; b.position = "Center"; b.age = 31; b.status = "Active"; b.statsTitle = "2026-27 regular season"
        a.splits = [StatLine(label: "Regular Season", stats: ["PTS": "31.9", "TO": "2.3", "GP": "30"])]
        b.splits = [StatLine(label: "Regular Season", stats: ["PTS": "23.5", "TO": "3.6", "GP": "31"])]
        a.careerTotal = ["PTS": "24.6"]
        b.awards = [Award(name: "MVP", seasons: ["2023-24", "2021-22", "2020-21"])]
        let comparison = Comparison(a, b)
        // No career for one, no playoffs and no contract for either: those sections are left out.
        #expect(comparison.sections.map(\.title) == ["Profile", "2026-27 season", "Titles and awards"])
        #expect(comparison.sections[0].facts)
        #expect(comparison.sections[0].rows.map(\.label) == ["Position", "Age"])
        let season = comparison.sections[1]
        #expect(season.rows.first { $0.label == "PTS" }?.lead == -1)
        #expect(season.rows.first { $0.label == "TO" }?.lead == -1)
        #expect(season.rows.first { $0.label == "GP" }?.lead == 1)
        #expect(comparison.sections[2].rows.first?.right == "3")
        // A retired player has no season to set against another's.
        b.status = "Inactive"
        #expect(!Comparison(a, b).sections.contains { $0.title == "2026-27 season" })
    }
}
