import AppKit
import NBAKit
import SwiftUI

/// `--snapshot <dir>` fetches live data and renders every screen to a PNG, in light and dark, without showing anything.
/// With `--only colleges` or `--only live`, only the college maps or a live box score.
@MainActor
enum Snapshot {
    static func run(to directory: String, only: String? = nil) {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            let model = AppModel()
            switch only {
            case "colleges":
                await colleges(model, to: directory)
                exit(0)
            case "live":
                await model.fetchCurrent()
                await live(model, to: directory)
                exit(0)
            default: break
            }
            await model.fetchCurrent()
            await model.fetch(TableKey(table: .cup, season: model.seasonYear))
            await shoot(model, "scores", to: directory)
            await live(model, to: directory)
            // Before tonight's games have started, the box score and the rest come from the day before.
            if !model.viewGames.contains(where: \.hasBoxScore) {
                model.stepDay(-1)
                await model.fetchView()
            }

            if let game = model.viewGames.first(where: \.hasBoxScore) {
                model.openBox(game)
                await model.fetchBox()
                await shoot(model, "box", to: directory)
                // The win probability with the pointer two thirds of the way in.
                if let box = model.boxes[game.id], box.winProbability.count > 1 {
                    let chart = WinProbabilityView(box: box, hovered: box.winProbability.count * 2 / 3)
                        .frame(width: Layout.detail).padding(.vertical, 12)
                    for dark in [false, true] {
                        await capture(chart, dark: dark, to: "\(directory)/winprobability-\(dark ? "dark" : "light").png")
                    }
                }
                if let player = model.boxes[game.id]?.teams.first?.starters.first {
                    model.openPlayer(player.athlete)
                    await model.fetchPlayer()
                    await shoot(model, "player", to: directory)
                    model.back()
                }
                // An injured player, for the estimated return.
                model.openPlayer("4396993")
                await model.fetchPlayer()
                await shoot(model, "player-injured", to: directory)
                model.back()
                // An MVP's card, then the voting of his first MVP and of his first All-NBA team.
                model.openPlayer("4278073")
                await model.fetchPlayer()
                await shoot(model, "player-mvp", to: directory)
                for (kind, name) in [(AwardKind.mvp, "award"), (.allNBA, "award-teams")] {
                    model.openAward(kind, season: 2025, me: "4278073")
                    await model.fetchAward()
                    await shoot(model, name, to: directory)
                    model.back()
                }
                model.back()
                do {
                }
                model.openTeam(game.home.team.id)
                await model.fetchTeam()
                await shoot(model, "team", to: directory)
                if let coach = model.teamPages[model.stack.last!]?.coaches.first {
                    model.openCoach(coach.code)
                    await model.fetchCoach()
                    await shoot(model, "coach", to: directory)
                    if let year = model.coaches[coach.code]?.coachOfTheYear.first.map(Season.endYear) {
                        model.openAward(.coy, season: year, me: coach.code)
                        await model.fetchAward()
                        await shoot(model, "award-coach", to: directory)
                        model.back()
                    }
                    model.back()
                }
                // A coach without a photo on Basketball-Reference, and one from long ago.
                for code in ["daignma99c", "auerbre99c"] {
                    model.openCoach(code)
                    await model.fetchCoach()
                    await shoot(model, "coach-\(code)", to: directory)
                    model.back()
                }
                model.stepTeamSeason(-1)
                await model.fetchTeam()
                await shoot(model, "team-past", to: directory)
                model.back()
                model.back()
            }

            model.openSearch()
            model.query = "sonics"
            try? await Task.sleep(for: .seconds(3))
            await shoot(model, "search", to: directory)
            model.back()

            model.stepDay(1)
            await model.fetchView()
            await shoot(model, "scores-next", to: directory)

            model.show(Tab.standings)
            await model.fetchStandings()
            await shoot(model, "standings", to: directory)
            for (table, name) in [(Table.cup, "cup"), (.playoffs, "playoffs")] {
                model.show(table)
                await model.fetchStandings()
                await shoot(model, name, to: directory)
                model.stepSeason(-1)
                await model.fetchStandings()
                await shoot(model, "\(name)-past", to: directory)
                model.stepSeason(1)
            }
            if let series = model.brackets[model.seasonYear - 1]?.finals, !series.games.isEmpty {
                model.openSeries(series)
                await shoot(model, "series", to: directory)
                model.back()
            }
            await colleges(model, to: directory)
            exit(0)
        }
        app.run()
    }

    /// A game being played, when there is one: the five on the court of each team are marked.
    private static func live(_ model: AppModel, to directory: String) async {
        guard let game = model.viewGames.first(where: { $0.state == .live }) else { return }
        model.openBox(game)
        await model.fetchBox()
        await shoot(model, "box-live", to: directory)
        model.back()
    }

    /// Kentucky from a player's card; Gonzaga up north, Hawaii in its inset, and UConn and Florida State found by their name
    /// alone, as a coach's page (or a card saved before ESPN's ids were kept) has it.
    private static func colleges(_ model: AppModel, to directory: String) async {
        for (id, name, file) in [("96", "Kentucky", "college"), ("2250", "Gonzaga", "college-north"),
                                 ("62", "Hawai'i", "college-hawaii"), (nil, "UConn", "college-by-name"),
                                 (nil, "Florida State", "college-by-name-espn")] {
            model.openCollege(id: id, name: name)
            await model.fetchCollege()
            await shoot(model, file, to: directory)
            model.back()
        }
    }

    private static func shoot(_ model: AppModel, _ name: String, to directory: String) async {
        for dark in [false, true] {
            await capture(PanelView(model: model), dark: dark, to: "\(directory)/\(name)-\(dark ? "dark" : "light").png")
        }
    }

    private static func capture(_ view: some View, dark: Bool, to file: String) async {
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        let window = NSWindow(contentRect: NSRect(x: -20000, y: 0, width: 400, height: 400),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        window.orderFrontRegardless()
        // A few passes: logos load, and the scroll area takes the height of its content once that is measured.
        for _ in 0..<8 {
            host.layoutSubtreeIfNeeded()
            window.setContentSize(host.fittingSize)
            try? await Task.sleep(for: .milliseconds(150))
        }
        if let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
            host.cacheDisplay(in: host.bounds, to: rep)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: file))
        }
        window.orderOut(nil)
    }
}
