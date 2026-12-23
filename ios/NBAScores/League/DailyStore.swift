import LeagueKit
import NBAKit
import Observation
import SwiftUI

/// A league whose scores go by the day, as baseball's and hockey's: the days of its season, the day the
/// scores open on and the one they show. Each league says how its days are had and loads their games.
@MainActor @Observable
class DailyStore: LeagueStore {
    /// Every day of the seasons on screen.
    var days: [String] = []
    /// Those of them with a game.
    var gameDays: Set<String> = []
    /// The day the scores open on: the one ESPN reports for now during a season.
    var currentDay = ""
    /// The day the scores show.
    var viewDay = ""
    /// The season ESPN takes for the current one, by its number there.
    var season = 0
    var failedDays: Set<String> = []

    var viewingCurrent: Bool { viewDay == currentDay }

    /// The days listed are those with a game only, weeks apart: each says its month.
    var sparse: Bool { false }

    /// Today by the East Coast's clock, as ESPN names its days.
    static var today: String { GameDay.eastern(Date()) }

    func go(to day: String) {
        guard days.contains(day), day != viewDay else { return }
        viewDay = day
    }

    /// The day ESPN reports for now and the calendar of its season.
    func fetchCurrent() async {}

    /// The games of a day.
    func load(_ day: String, force: Bool = false) async {}
}
