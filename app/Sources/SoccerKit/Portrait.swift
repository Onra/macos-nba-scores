import Foundation
import LeagueKit
import NBAKit

/// A player's portrait. ESPN has few for football, so FotMob's are used: its search gives its id of a
/// player from his name, and its pictures are filed by that id.
public enum Portraits {
    /// FotMob's search of players, clubs and leagues by name.
    static func search(_ name: String) -> URL? {
        var parts = URLComponents(string: "https://apigw.fotmob.com/searchapi/suggest")
        parts?.queryItems = [URLQueryItem(name: "term", value: name), URLQueryItem(name: "lang", value: "en")]
        return parts?.url
    }

    public static func picture(_ id: String) -> URL? {
        URL(string: "https://images.fotmob.com/image_resources/playerimages/\(id).png")
    }

    /// FotMob's id of the player among what its search answers: the one of that name, of that club when
    /// several share the name. The two sites do not always write a name alike, so the first answer is
    /// taken too when it plays for that club.
    static func pick(_ json: JSON, name: String, club: String) -> String? {
        struct Option { let name: String, id: String, club: String }
        let options = json["squadMemberSuggest"].array.flatMap { $0["options"].array }
            .filter { $0["payload"]["isCoach"].bool != true }
            .map { Option(name: SoccerLibrary.plain(String($0["text"].text.prefix { $0 != "|" })), id: $0["payload"]["id"].text,
                          club: SoccerLibrary.plain($0["payload"]["teamName"].text)) }
            .filter { !$0.id.isEmpty }
        let club = SoccerLibrary.plain(club)
        func same(_ other: String) -> Bool { !club.isEmpty && !other.isEmpty && (other.contains(club) || club.contains(other)) }
        let named = options.filter { $0.name == SoccerLibrary.plain(name) }
        if let one = named.first(where: { same($0.club) }) ?? named.first { return one.id }
        return options.first.flatMap { same($0.club) ? $0.id : nil }
    }
}

extension SoccerLibrary {
    /// The portrait of a player ESPN has none of, from FotMob. Found once and kept; a player not found is
    /// looked for again after a week.
    public func portrait(athlete: String, name: String, club: String) async -> URL? {
        let key = shared.key("portrait-\(athlete)")
        if let cached = cache.load(String.self, key), !cached.value.isEmpty || cached.age < 7 * 86400 {
            return cached.value.isEmpty ? nil : Portraits.picture(cached.value)
        }
        guard let url = Portraits.search(name), let json = await web.optionalJSON(url, timeout: 8) else { return nil }
        var found = Portraits.pick(json, name: name, club: club) ?? ""
        // FotMob knows more players than it has pictures of.
        if let picture = Portraits.picture(found), !found.isEmpty, (try? await web.data(picture, timeout: 8)) == nil { found = "" }
        cache.save(found, key)
        return found.isEmpty ? nil : Portraits.picture(found)
    }
}
