import Foundation
import Testing
@testable import CourtsideCore

struct AreaAlertTests {
    /// Saturday 2026-11-28 12:00 Berlin.
    let now = GameFactory.now
    /// Viersen.
    let location = GeoPoint(latitude: 51.2556, longitude: 6.3947)

    var data: StaticData {
        StaticData(
            season: "2026-2027", leagues: Fixtures.leagues,
            clubs: [
                Club(id: "trier", name: "Gladiators Trier", league: .proA, venueId: "v-near", ticketURL: URL(string: "https://tickets.example.org")),
                Club(id: "giessen", name: "Gießen 46ers", league: .proA, venueId: "v-other", website: URL(string: "https://giessen.example.org")),
                Club(id: "bbl", name: "BBL Club", league: .bbl, venueId: "v-near2", website: URL(string: "https://bbl.example.org")),
                Club(id: "far", name: "Far Club", league: .proA, venueId: "v-far")
            ],
            venues: [
                // ~23 km from Viersen.
                Venue(id: "v-near", name: "Arena Nah", street: "Weg 1", postalCode: "41061", city: "Mönchengladbach", latitude: 51.19, longitude: 6.66),
                Venue(id: "v-near2", name: "Halle Nah", latitude: 51.30, longitude: 6.50),
                Venue(id: "v-other", latitude: 50.58, longitude: 8.69),
                Venue(id: "v-far", name: "Weit weg", latitude: 48.14, longitude: 11.58)
            ]
        )
    }

    func game(_ id: String, league: LeagueID = .proA, home: String = "trier", away: String = "giessen", hoursFromNow: Double, status: GameStatus = .scheduled, venue: String = "v-near") -> Game {
        Game(id: id, league: league, season: "2026-2027", round: 1, homeClubId: home, awayClubId: away,
             homeTeamName: home, awayTeamName: away, tipOff: now + hoursFromNow * 3600, venueId: venue,
             status: status, lastUpdated: now)
    }

    var settings: AreaAlertSettings {
        var settings = AreaAlertSettings()
        settings.isEnabled = true
        settings.radiusKm = 50
        settings.leagues = [.proA, .proB]
        settings.includeFavoritesAlways = true
        return settings
    }

    func matches(_ games: [Game], settings: AreaAlertSettings? = nil, favorites: Set<String> = [], lead: TimeInterval = AreaAlertPlanner.minimumLeadTime) -> [String] {
        AreaAlertPlanner.matches(games: games, data: data, settings: settings ?? self.settings, favoriteClubIds: favorites,
                                 location: location, now: now, minimumLeadTime: lead).map(\.game.id)
    }

    @Test func radiusFilter() {
        let games = [game("near", hoursFromNow: 7), game("far", home: "far", hoursFromNow: 7, venue: "v-far")]
        #expect(matches(games) == ["near"])
        var small = settings
        small.radiusKm = 10
        #expect(matches(games, settings: small).isEmpty)
    }

    @Test func leagueAndFavoriteFilter() {
        let games = [game("proa", hoursFromNow: 7), game("bbl", league: .bbl, home: "bbl", hoursFromNow: 8, venue: "v-near2")]
        #expect(matches(games) == ["proa"])
        // BBL is not selected, but a favorite always counts …
        #expect(matches(games, favorites: ["bbl"]) == ["proa", "bbl"])
        // … unless "Favoriten immer melden" is off.
        var noFavorites = settings
        noFavorites.includeFavoritesAlways = false
        #expect(matches(games, settings: noFavorites, favorites: ["bbl"]) == ["proa"])
    }

    @Test func onlyTodayAndAtLeastOneHourAhead() {
        let games = [
            game("soon", hoursFromNow: 0.5),
            game("started", hoursFromNow: -0.5, status: .live(period: 1, clock: nil)),
            game("ok", hoursFromNow: 1.5),
            game("tomorrow", hoursFromNow: 24),
            game("cancelled", hoursFromNow: 5, status: .cancelled)
        ]
        #expect(matches(games) == ["ok"])
        // The in-app card also shows games starting soon.
        #expect(matches(games, lead: 0) == ["soon", "ok"])
    }

    @Test func eachGameOnlyOncePerDay() {
        let found = AreaAlertPlanner.matches(games: [game("a", hoursFromNow: 6), game("b", hoursFromNow: 7)], data: data,
                                             settings: settings, favoriteClubIds: [], location: location, now: now)
        let reported: Set<String> = [AreaAlertPlanner.reportKey(gameId: "a", now: now)]
        #expect(AreaAlertPlanner.unreported(found, reportedKeys: reported, now: now).map(\.game.id) == ["b"])
        // A report from yesterday does not block today.
        let yesterday: Set<String> = [AreaAlertPlanner.reportKey(gameId: "a", now: now - 86400)]
        #expect(AreaAlertPlanner.unreported(found, reportedKeys: yesterday, now: now).count == 2)
        #expect(AreaAlertPlanner.reportKey(gameId: "a", now: now) == "2026-11-28|a")
    }

    @Test func singleNotificationWithTicketsAndRoute() throws {
        let found = AreaAlertPlanner.matches(games: [game("a", hoursFromNow: 7.5)], data: data, settings: settings,
                                             favoriteClubIds: [], location: location, now: now)
        let note = try #require(AreaAlertPlanner.notification(for: found, data: data))
        #expect(note.title == "Heute in deiner Nähe 🏀")
        #expect(note.body.hasPrefix("ProA: Gladiators Trier – Gießen 46ers, 19:30 Uhr, Arena Nah, "))
        #expect(note.body.hasSuffix(" km"))
        #expect(note.ticketURL?.host == "tickets.example.org")
        #expect(note.hasTicketShop)
        #expect(note.directionsURL?.host == "maps.apple.com")
        #expect(note.gameIds == ["a"])
    }

    @Test func combinedNotificationAndWebsiteFallback() throws {
        let games = [
            game("x", home: "giessen", away: "trier", hoursFromNow: 6, venue: "v-near"),
            game("y", hoursFromNow: 8),
            game("z", hoursFromNow: 9)
        ]
        let found = AreaAlertPlanner.matches(games: games, data: data, settings: settings, favoriteClubIds: [], location: location, now: now)
        let note = try #require(AreaAlertPlanner.notification(for: found, data: data))
        #expect(note.title == "3 Spiele heute in deiner Nähe 🏀")
        #expect(note.body.split(separator: "\n").count == 3)
        #expect(note.body.hasPrefix("18:00 ProA: Gießen 46ers – Gladiators Trier ("))
        // The first game's home club has no ticket shop: the website is used.
        #expect(note.primaryGameId == "x")
        #expect(note.ticketURL?.host == "giessen.example.org")
        #expect(!note.hasTicketShop)
        #expect(AreaAlertPlanner.notification(for: [], data: data) == nil)
    }

    @Test func nextDailyCheck() {
        #expect(BerlinTime.dateTime(AreaAlertPlanner.nextDailyCheck(hour: 10, now: now)) == "29.11.2026, 10:00")
        #expect(BerlinTime.dateTime(AreaAlertPlanner.nextDailyCheck(hour: 15, now: now)) == "28.11.2026, 15:00")
    }
}
