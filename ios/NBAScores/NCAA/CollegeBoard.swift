import LeagueKit
import NBAKit
import Observation
import SwiftUI

/// Which games of a college league the scores list. A league's teams are too many to list them all by
/// default: the games of the ranked teams are, or those of a conference, with the favourites' always.
enum CollegeFilter: Hashable {
    case top25
    /// ESPN's number of the conference.
    case conference(String)
    case everyone

    /// What is kept from one launch to the next.
    var stored: String {
        switch self {
        case .top25: "top25"
        case .conference(let id): "conference:\(id)"
        case .everyone: "everyone"
        }
    }

    init(stored: String?) {
        switch stored {
        case "everyone": self = .everyone
        case let text? where text.hasPrefix("conference:"): self = .conference(String(text.dropFirst(11)))
        default: self = .top25
        }
    }
}

/// What a college league has that the professional ones do not: the polls that rank its teams, its
/// conferences and their standings, and the choice of the games its scores list. College football's
/// model and college basketball's each have one.
@MainActor @Observable
final class CollegeBoard {
    private let shared: LeagueLibrary
    private let sport: Sport

    var filter: CollegeFilter { didSet { UserDefaults.standard.set(filter.stored, forKey: "filter.\(sport.rawValue)") } }
    private(set) var polls: [Poll] = []
    private(set) var failedPolls = false
    private(set) var conferences: [ConferenceTable] = []
    private(set) var failedConferences = false
    /// The conference of each team, by ESPN's id of the team.
    private(set) var conferenceOf: [String: String] = [:]
    /// The poll and the conference the standings show, once one is picked.
    var pollKind: String?
    var conferenceID: String?
    @ObservationIgnored private var askedPolls = Date.distantPast
    @ObservationIgnored private var askedConferences = Date.distantPast

    init(sport: Sport, shared: LeagueLibrary) {
        self.sport = sport
        self.shared = shared
        filter = CollegeFilter(stored: UserDefaults.standard.string(forKey: "filter.\(sport.rawValue)"))
    }

    /// Every team the league follows: "All FBS".
    var everyoneTitle: String { sport == .cfb ? "All FBS" : "All Division I" }

    func title(_ filter: CollegeFilter) -> String {
        switch filter {
        case .top25: "Top 25"
        case .everyone: everyoneTitle
        case .conference(let id): conferences.first { $0.id == id }?.short ?? "Conference"
        }
    }

    /// Whether the scores list a game: a favourite team's always, whatever is picked.
    func shows(_ game: Game, favorites: Set<String>) -> Bool {
        let ids = [game.away.team.id, game.home.team.id]
        if ids.contains(where: favorites.contains) { return true }
        switch filter {
        case .top25: return game.away.rank != nil || game.home.rank != nil
        case .everyone: return true
        case .conference(let id): return ids.contains { conferenceOf[$0] == id }
        }
    }

    /// The polls to read, the committee's first while it ranks: the seeds of a playoff are its tree's.
    var readable: [Poll] { polls.filter { !$0.seeding } }

    /// The poll on screen: the one picked, else the writers'.
    var poll: Poll? {
        readable.first { $0.kind == pollKind } ?? readable.first { $0.kind == "ap" } ?? readable.first
    }

    /// The conference on screen: the one picked, else the one the scores are limited to, else a favourite
    /// team's, else that of the first team of the poll.
    func conference(favorites: Set<String>) -> ConferenceTable? {
        if let picked = conferences.first(where: { $0.id == conferenceID }) { return picked }
        if case .conference(let id) = filter, let shown = conferences.first(where: { $0.id == id }) { return shown }
        if let mine = favorites.compactMap({ conferenceOf[$0] }).first, let table = conferences.first(where: { $0.id == mine }) { return table }
        if let best = poll?.ranks.first.flatMap({ conferenceOf[$0.team.id] }), let table = conferences.first(where: { $0.id == best }) { return table }
        return conferences.first
    }

    /// The polls change once a week and the standings after each game: neither is asked for at every
    /// refresh of the scores.
    func fetchPolls(force: Bool = false) async {
        if !force, !polls.isEmpty, Date().timeIntervalSince(askedPolls) < 1800 { return }
        askedPolls = Date()
        if let list = await shared.polls(force: force) {
            polls = list
            failedPolls = false
        } else if polls.isEmpty {
            failedPolls = true
        }
    }

    func fetchConferences(force: Bool = false) async {
        if !force, !conferences.isEmpty, Date().timeIntervalSince(askedConferences) < 600 { return }
        askedConferences = Date()
        if let list = await shared.conferences(force: force) {
            conferences = list
            conferenceOf = list.byTeam
            failedConferences = false
        } else if conferences.isEmpty {
            failedConferences = true
        }
    }
}
