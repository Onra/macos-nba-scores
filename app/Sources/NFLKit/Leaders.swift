import Foundation
import LeagueKit
import NBAKit

/// A figure the players of the league are ranked on.
public enum NFLLeaderStat: String, CaseIterable, Sendable, Codable {
    case passingYards, passingTouchdowns, passerRating
    case rushingYards, rushingTouchdowns
    case receptions, receivingYards, receivingTouchdowns
    case tackles, sacks, interceptions
    case points

    public var title: String {
        switch self {
        case .passingYards: "Passing yards"
        case .passingTouchdowns: "Passing TD"
        case .passerRating: "Passer rating"
        case .rushingYards: "Rushing yards"
        case .rushingTouchdowns: "Rushing TD"
        case .receptions: "Receptions"
        case .receivingYards: "Receiving yards"
        case .receivingTouchdowns: "Receiving TD"
        case .tackles: "Tackles"
        case .sacks: "Sacks"
        case .interceptions: "Interceptions"
        case .points: "Points"
        }
    }

    /// What stands under the figure.
    public var unit: String {
        switch self {
        case .passingYards, .rushingYards, .receivingYards: "YDS"
        case .passingTouchdowns, .rushingTouchdowns, .receivingTouchdowns: "TD"
        case .passerRating: "RTG"
        case .receptions: "REC"
        case .tackles: "TKL"
        case .sacks: "SACKS"
        case .interceptions: "INT"
        case .points: "PTS"
        }
    }

    /// Where ESPN keeps the figure: the table to ask for, and in it the group and the name of the column.
    var column: (category: String, group: String, name: String) {
        switch self {
        case .passingYards: ("offense:passing", "passing", "passingYards")
        case .passingTouchdowns: ("offense:passing", "passing", "passingTouchdowns")
        case .passerRating: ("offense:passing", "passing", "QBRating")
        case .rushingYards: ("offense:rushing", "rushing", "rushingYards")
        case .rushingTouchdowns: ("offense:rushing", "rushing", "rushingTouchdowns")
        case .receptions: ("offense:receiving", "receiving", "receptions")
        case .receivingYards: ("offense:receiving", "receiving", "receivingYards")
        case .receivingTouchdowns: ("offense:receiving", "receiving", "receivingTouchdowns")
        case .tackles: ("defense", "defensive", "totalTackles")
        case .sacks: ("defense", "defensive", "sacks")
        case .interceptions: ("defense", "defensiveInterceptions", "interceptions")
        case .points: ("scoring", "scoring", "totalPoints")
        }
    }

    /// ESPN's table of the players ranked on the figure, the best first.
    /// `season`: the year it starts; 0 for the one being played.
    public func url(season: Int = 0, limit: Int = 25, league: League = .nfl) -> URL {
        let column = column
        var address = "\(league.web)/statistics/byathlete?isqualified=true&page=1&limit=\(limit)"
            + "&category=\(column.category.replacingOccurrences(of: ":", with: "%3A"))&sort=\(column.group).\(column.name)%3Adesc"
        if season > 0 { address += "&season=\(season)&seasontype=2" }
        return URL(string: address)!
    }

    public func parse(_ json: JSON) -> [Leader] {
        Leaders.parse(json, group: column.group, name: column.name)
    }
}
