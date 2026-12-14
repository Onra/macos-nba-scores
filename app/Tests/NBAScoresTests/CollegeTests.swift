import Foundation
import Testing
@testable import NBAKit

func kentucky() throws -> College {
    var college = College()
    college.setTeam(try fixture("college-team"))
    college.setTeamArticle(try #require(Wiki.opening(try fixture("wiki-college-team"))).text)
    college.setUniversity(try fixture("wiki-university"))
    return college
}

@Suite struct CollegeTests {
    @Test func team() throws {
        let college = try kentucky()
        #expect(college.id == "96")
        #expect(college.team == "Kentucky Wildcats")
        #expect(college.color == "0033a0")
        #expect(college.logo?.absoluteString == "https://a.espncdn.com/i/teamlogos/ncaa/500/96.png")
        #expect(college.season == "3-1 · 1st in SEC")
    }

    @Test func teamArticle() throws {
        let college = try kentucky()
        #expect(college.conference == "SEC")
        #expect(college.arena == "Rupp Arena · 20,545")
        #expect(college.coach == "Mark Pope")
        #expect(college.allTime == "2,444–784")
        #expect(college.championships == ["1948", "1949", "1951", "1958", "1978", "1996", "1998", "2012"])
        #expect(college.finalFours == 17)
    }

    @Test func university() throws {
        let college = try kentucky()
        #expect(college.title == "University of Kentucky")
        #expect(college.wikipedia?.absoluteString == "https://en.wikipedia.org/wiki/University_of_Kentucky")
        #expect(college.latitude == 38.0325)
        #expect(college.longitude == -84.5025)
        #expect(college.founded == "1865")
        #expect(college.students == "35,952")
        #expect(college.kind == "Public land-grant research university")
        #expect(college.city == "Lexington, Kentucky")
        #expect(college.summary.hasPrefix("The University of Kentucky (UK, UKY, or U of K) is a public land-grant"))
    }

    @Test func clean() {
        #expect(Wiki.clean("{{Start date and age|1865|02|22|br=y}}") == "1865")
        #expect(Wiki.clean("35,952 (fall 2024)<ref name=CPE>{{Cite web|title=x}}</ref>") == "35,952 (fall 2024)")
        #expect(Wiki.clean("[[Carnesecca Arena]] (5,260) <br> [[Madison Square Garden]] (19,812)")
            == "Carnesecca Arena (5,260), Madison Square Garden (19,812)")
        #expect(Wiki.clean("[[Southeastern Conference|SEC]] <!-- note -->") == "SEC")
        #expect(Wiki.linkTarget("[[St. John's University (New York City)|St. John's University]]") == "St. John's University (New York City)")
    }

    @Test func infobox() {
        let box = Wiki.infobox("intro {{Infobox university\n| name = A {{nowrap|B|C}}\n| NCAA_champion = [[1999 x|1999]]\n}} after | x = y")
        #expect(box["name"] == "A {{nowrap|B|C}}")
        #expect(box["ncaachampion"] == "[[1999 x|1999]]")
        #expect(box["x"] == nil)
    }

    @Test func projection() throws {
        // us-atlas's canvas: the lower 48 in the middle, Alaska and Hawaii in their insets at the bottom left.
        // Inside the bounds of Kentucky (614-747, 283-352) and of California (18-163, 160-407) in the atlas.
        let lexington = try #require(AlbersUSA.project(latitude: 38.0325, longitude: -84.5025))
        #expect((680...720).contains(lexington.x) && (290...320).contains(lexington.y))
        let la = try #require(AlbersUSA.project(latitude: 34.0722, longitude: -118.4427))
        #expect((60...110).contains(la.x) && (340...380).contains(la.y))
        let honolulu = try #require(AlbersUSA.project(latitude: 21.3, longitude: -157.82))
        #expect(honolulu.x < 400 && honolulu.y > 500)
        let anchorage = try #require(AlbersUSA.project(latitude: 61.2, longitude: -149.9))
        #expect(anchorage.x < 250 && anchorage.y > 450)
        #expect(AlbersUSA.project(latitude: 48.85, longitude: 2.35) == nil)
    }
}

@Suite struct CollegeArticleTests {
    @Test func plainUniversityAndSeveralArenas() {
        let text = """
        {{Infobox CBB Team
        |university = University of Hawaiʻi at Mānoa
        |location = [[Honolulu]], [[Hawaii]], United States
        |arena = [[Harry A. Gampel Pavilion]] (10,244) <br> [[PeoplesBank Arena]] (15,495)
        }}
        """
        var college = College()
        college.setTeamArticle(text)
        #expect(College.university(teamArticle: text) == "University of Hawaiʻi at Mānoa")
        #expect(College.town(teamArticle: text) == "Honolulu")
        #expect(college.city == "Honolulu, Hawaii")
        #expect(college.arena == "Harry A. Gampel Pavilion (10,244)")
    }
}

@Suite struct AlumniTests {
    @Test func codes() throws {
        let index = Alumni.index(html: try page("bbref-colleges"))
        #expect(Alumni.code(["Kentucky"], index: index) == "kentucky")
        #expect(Alumni.code(["UConn"], index: index) == "uconn")
        #expect(Alumni.code(["Hawai'i"], index: index) == "hawaii")
        #expect(Alumni.code(["University of Maine"], index: index) == "maine")
        #expect(Alumni.code(["St. John's"], index: index) == "stjohns")
        #expect(Alumni.code(["Texas A&M"], index: index) == "texasam")
        #expect(Alumni.code(["Miami"], index: index) == "miamifl")
        #expect(Alumni.code(["Miami (OH)"], index: index) == "miamioh")
        #expect(Alumni.code(["North Carolina"], index: index) == "unc")
        #expect(Alumni.code(["", "Nowhere State", "Duke"], index: index) == "duke")
        #expect(Alumni.code(["Nowhere State"], index: index) == nil)
    }

    @Test func players() throws {
        let found = Alumni.parse(html: try page("bbref-college-kentucky"))
        #expect(found.count == 141)
        let points = found.players.map(\.points)
        #expect(points == points.sorted(by: >))
        let bam = try #require(found.players.first { $0.id == "adebaba01" })
        #expect(bam.name == "Bam Adebayo")
        #expect(bam.years == "2018–2027")
        #expect(bam.games == 653)
        #expect(bam.points == 10644)
        #expect(bam.ppg == "16.3")
        #expect(bam.rpg == "9.0")
        #expect(bam.active)
        #expect(found.players.first { $0.id == "aleksch01" }?.active == false)
        let issel = try #require(found.players.first)
        #expect(issel.name == "Dan Issel")
        #expect(issel.hallOfFame)
        #expect(!bam.hallOfFame)
    }
}

@Suite struct CollegeIndexTests {
    @Test func namesFindTheirTeam() throws {
        let index = College.teamIndex(try fixture("college-teams"))
        #expect(index[Alumni.key("Florida State")] == "52")
        #expect(index[Alumni.key("UConn")] == "41")
        #expect(index[Alumni.key("University of Maine")] == "311")
        #expect(index[Alumni.key("Kentucky")] == "96")
        #expect(index[Alumni.key("Miami (OH)")] != index[Alumni.key("Miami")])
        #expect(index["Florida State Seminoles men's basketball"] == "52")
    }

    @Test func aRivalryIsNoTeamArticle() {
        let rivalry = "{{Infobox college rivalry\n| name = Florida–Florida State men's basketball rivalry\n| team1 = [[Florida Gators]]\n}}"
        #expect(College.university(teamArticle: rivalry) == nil)
    }
}
