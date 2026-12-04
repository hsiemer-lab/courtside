import Foundation
import Testing
@testable import CourtsideCore

struct WidgetSnapshotTests {
    let now = GameFactory.now
    var data: StaticData {
        StaticData(
            season: "2026-2027", leagues: Fixtures.leagues,
            clubs: [
                Club(id: "ulm", name: "ratiopharm ulm", league: .bbl, venueId: "v", logoAsset: "club-bbl-ulm", primaryColorHex: "#F28C00"),
                Club(id: "hh", name: "Veolia Towers Hamburg", league: .bbl, venueId: "v2")
            ],
            venues: [Venue(id: "v", name: "ratiopharm arena", todo: true), Venue(id: "v2", todo: true)]
        )
    }

    func game(_ id: String, hours: Double, status: GameStatus = .scheduled, home: String = "ulm", away: String = "hh") -> Game {
        Game(id: id, league: .bbl, season: "2026-2027", round: 1, homeClubId: home, awayClubId: away,
             homeTeamName: "H", awayTeamName: "A", tipOff: now + hours * 3600, venueId: "v", status: status,
             homeScore: status == .scheduled ? nil : 50, awayScore: status == .scheduled ? nil : 48, lastUpdated: now)
    }

    @Test func liveFirstThenUpcoming() {
        let games = [
            game("next", hours: 30),
            game("live", hours: -1, status: .live(period: 3, clock: "02:00")),
            game("later", hours: 60),
            game("past", hours: -48, status: .finished),
            game("other", hours: 5, home: "x", away: "y")
        ]
        let snapshot = WidgetSnapshot.make(games: games, favoriteClubIds: ["ulm"], data: data, now: now)
        #expect(snapshot.games.map(\.id) == ["live", "next", "later"])
        let live = snapshot.games[0]
        #expect(live.isLive && live.homeScore == 50 && live.statusText == "Q3 · 02:00")
        #expect(live.homeName == "ratiopharm ulm" && live.homeShortName == "ulm")
        #expect(live.awayShortName == "Hamburg")
        #expect(live.homeLogo == "club-bbl-ulm.png" && live.awayLogo == nil)
        #expect(live.homeColorHex == "#F28C00")
        #expect(live.venueName == "ratiopharm arena")
        #expect(live.leagueShortName == "BBL")
        #expect(snapshot.hasFavorites)
    }

    @Test func latestResultWhenNothingUpcoming() {
        let games = [game("old", hours: -72, status: .finished), game("new", hours: -24, status: .finished)]
        let snapshot = WidgetSnapshot.make(games: games, favoriteClubIds: ["hh"], data: data, now: now)
        #expect(snapshot.games.map(\.id) == ["new"])
        #expect(snapshot.games[0].isFinished)
        #expect(WidgetSnapshot.make(games: games, favoriteClubIds: [], data: data, now: now) == WidgetSnapshot(generatedAt: now, games: [], hasFavorites: false))
    }

    @Test func refreshAtNextTipOffOrIn30Minutes() {
        let soon = WidgetSnapshot.make(games: [game("a", hours: 0.25)], favoriteClubIds: ["ulm"], data: data, now: now)
        #expect(soon.nextRefresh(after: now) == now + 0.25 * 3600)
        let later = WidgetSnapshot.make(games: [game("a", hours: 5)], favoriteClubIds: ["ulm"], data: data, now: now)
        #expect(later.nextRefresh(after: now) == now + 1800)
    }

    @Test func roundTripsAsJSON() throws {
        let snapshot = WidgetSnapshot.make(games: [game("a", hours: 5)], favoriteClubIds: ["ulm"], data: data, now: now)
        let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded == snapshot)
    }

    @Test(arguments: [("ratiopharm ulm", "ulm"), ("Veolia Towers Hamburg", "Hamburg"), ("ALBA BERLIN", "BERLIN"),
                      ("Eisbären Bremerhaven", "Bremerhaven"), ("Bonn", "Bonn"), ("halfit Lions", "Lions")])
    func shortNames(name: String, expected: String) {
        #expect(WidgetGame.shortName(name) == expected)
    }
}
