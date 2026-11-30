import Foundation
import Testing
@testable import CourtsideCore

enum GameFactory {
    /// 2026-11-28 12:00 Berlin (11:00 UTC), a Saturday.
    static let now = Date(timeIntervalSince1970: 1_795_863_600)
    static let hour: TimeInterval = 3600
    static let day: TimeInterval = 86400

    static func game(
        _ id: String,
        league: LeagueID = .bbl,
        home: String = "a",
        away: String = "b",
        tipOff: Date,
        status: GameStatus = .scheduled,
        round: Int? = 1,
        lastUpdated: Date = now,
        venueId: String? = nil,
        providerVenueName: String? = nil
    ) -> Game {
        Game(
            id: id, league: league, season: "2026-2027", round: round,
            homeClubId: home, awayClubId: away, homeTeamName: home.uppercased(), awayTeamName: away.uppercased(),
            tipOff: tipOff, venueId: venueId, providerVenueName: providerVenueName, status: status,
            homeScore: status == .scheduled ? nil : 80, awayScore: status == .scheduled ? nil : 70,
            lastUpdated: lastUpdated
        )
    }
}

struct BerlinTimeTests {
    @Test func formatsInBerlinTime() {
        #expect(BerlinTime.isoDay(GameFactory.now) == "2026-11-28")
        #expect(BerlinTime.time(GameFactory.now) == "12:00")
        // 23:30 UTC is already the next day in Berlin.
        let lateUTC = Date(timeIntervalSince1970: 1_795_908_600)
        #expect(BerlinTime.isoDay(lateUTC) == "2026-11-29")
        #expect(BerlinTime.time(lateUTC) == "00:30")
        // Summer time: 2026-09-18 18:00 UTC = 20:00 Berlin.
        #expect(BerlinTime.time(Date(timeIntervalSince1970: 1_789_754_400)) == "20:00")
    }

    @Test func germanDayNames() {
        #expect(BerlinTime.longDay(GameFactory.now) == "Samstag, 28. November 2026")
        #expect(BerlinTime.dateTime(GameFactory.now) == "28.11.2026, 12:00")
    }
}

struct RefreshPlannerTests {
    let now = GameFactory.now

    @Test func firstLoadFetchesEverything() {
        let plan = RefreshPlanner.plan(leagues: [.dbbl1, .bbl], lastScheduleFetch: [:], lastStandingsFetch: [:], games: [], now: now, includeToday: true)
        #expect(plan.schedules == [.bbl, .dbbl1])
        #expect(plan.standings == [.bbl, .dbbl1])
        #expect(plan.resultDays.isEmpty)
    }

    @Test func scheduleAtMostEvery12Hours() {
        let fresh = RefreshPlanner.plan(
            leagues: [.bbl], lastScheduleFetch: [.bbl: now - 11 * GameFactory.hour],
            lastStandingsFetch: [.bbl: now - 11 * GameFactory.hour], games: [], now: now, includeToday: false
        )
        #expect(fresh.isEmpty)
        let stale = RefreshPlanner.plan(
            leagues: [.bbl], lastScheduleFetch: [.bbl: now - 12 * GameFactory.hour],
            lastStandingsFetch: [.bbl: now - GameFactory.hour], games: [], now: now, includeToday: false
        )
        #expect(stale.schedules == [.bbl])
        #expect(stale.standings == [.bbl])
    }

    @Test func pendingResultsAreFetchedByDayButFinishedGamesAreNot() {
        let games = [
            GameFactory.game("finished", tipOff: now - GameFactory.day, status: .finished),
            GameFactory.game("pending", tipOff: now - GameFactory.day - GameFactory.hour),
            GameFactory.game("future", tipOff: now + GameFactory.day),
            GameFactory.game("ancient", tipOff: now - 10 * GameFactory.day),
            GameFactory.game("postponed", tipOff: now - 2 * GameFactory.day, status: .postponed),
            GameFactory.game("other-league", league: .proA, tipOff: now - 2 * GameFactory.day)
        ]
        let plan = RefreshPlanner.plan(
            leagues: [.bbl], lastScheduleFetch: [.bbl: now - GameFactory.hour],
            lastStandingsFetch: [.bbl: now - GameFactory.hour], games: games, now: now, includeToday: false
        )
        #expect(plan.schedules.isEmpty)
        #expect(plan.resultDays == [BerlinTime.startOfDay(now - GameFactory.day)])
        // New results change the table.
        #expect(plan.standings == [.bbl])
    }

    @Test func pullToRefreshAddsTodayOnlyIfThereAreGamesToday() {
        let recent: [LeagueID: Date] = [.bbl: now - GameFactory.hour]
        let noGames = RefreshPlanner.plan(leagues: [.bbl], lastScheduleFetch: recent, lastStandingsFetch: recent, games: [], now: now, includeToday: true)
        #expect(noGames.isEmpty)
        let tonight = [GameFactory.game("tonight", tipOff: now + 7 * GameFactory.hour)]
        let plan = RefreshPlanner.plan(leagues: [.bbl], lastScheduleFetch: recent, lastStandingsFetch: recent, games: tonight, now: now, includeToday: true)
        #expect(plan.resultDays == [BerlinTime.startOfDay(now)])
        #expect(plan.schedules.isEmpty)
    }

    @Test func mergeKeepsNewerVersion() {
        let old = GameFactory.game("g", tipOff: now, status: .scheduled, lastUpdated: now - GameFactory.hour)
        let new = GameFactory.game("g", tipOff: now, status: .finished, lastUpdated: now)
        #expect(GameMerger.merge(cached: ["g": old], incoming: [new])["g"]?.status == .finished)
        #expect(GameMerger.merge(cached: ["g": new], incoming: [old])["g"]?.status == .finished)
        #expect(GameMerger.merge(cached: [:], incoming: [old, new]).count == 1)
    }
}

struct GameFeedTests {
    let now = GameFactory.now

    @Test func buildsSectionsForFavorites() {
        let games = [
            GameFactory.game("live", home: "fav", tipOff: now - GameFactory.hour, status: .live(period: 2, clock: nil)),
            GameFactory.game("today-later", away: "fav", tipOff: now + 6 * GameFactory.hour),
            GameFactory.game("today-early-finished", home: "fav", tipOff: now - 2 * GameFactory.hour, status: .finished),
            GameFactory.game("tomorrow", home: "fav", tipOff: now + GameFactory.day),
            GameFactory.game("next-week", home: "fav", tipOff: now + 7 * GameFactory.day),
            GameFactory.game("yesterday", home: "fav", tipOff: now - GameFactory.day, status: .finished),
            GameFactory.game("last-week", away: "fav", tipOff: now - 7 * GameFactory.day, status: .finished),
            GameFactory.game("other", home: "x", away: "y", tipOff: now + GameFactory.day),
            GameFactory.game("cancelled", home: "fav", tipOff: now + 2 * GameFactory.day, status: .cancelled)
        ]
        let feed = GameFeed.build(games: games, favoriteClubIds: ["fav"], now: now, upcomingLimit: 5, recentLimit: 1)
        #expect(feed.live.map(\.id) == ["live"])
        #expect(feed.today.map(\.id) == ["today-early-finished", "today-later"])
        #expect(feed.upcoming.map(\.id) == ["tomorrow", "next-week"])
        #expect(feed.recent.map(\.id) == ["yesterday"])
    }

    @Test func emptyWithoutFavorites() {
        let games = [GameFactory.game("g", tipOff: now)]
        #expect(GameFeed.build(games: games, favoriteClubIds: [], now: now).isEmpty)
    }

    @Test func matchdaysAndCurrentRound() {
        let games = [
            GameFactory.game("r2", tipOff: now + GameFactory.day, round: 2),
            GameFactory.game("r1b", tipOff: now - GameFactory.day, status: .finished, round: 1),
            GameFactory.game("r1a", tipOff: now - 2 * GameFactory.day, status: .finished, round: 1),
            GameFactory.game("playoff", tipOff: now + 9 * GameFactory.day, round: nil)
        ]
        let matchdays = Matchday.group(games)
        #expect(matchdays.map(\.round) == [1, 2, nil])
        #expect(matchdays[0].games.map(\.id) == ["r1a", "r1b"])
        #expect(matchdays[0].title == "1. Spieltag")
        #expect(Matchday.currentIndex(in: matchdays) == 1)

        let finished = Matchday.group([GameFactory.game("a", tipOff: now, status: .finished, round: 1)])
        #expect(Matchday.currentIndex(in: finished) == 0)
        #expect(Matchday.currentIndex(in: []) == nil)
    }
}

struct GamePresentationTests {
    let now = GameFactory.now
    let venue = Venue(id: "v", name: "ratiopharm arena", street: "Europastraße 25", postalCode: "89231", city: "Neu-Ulm", latitude: 48.38, longitude: 10.0)
    var data: StaticData {
        StaticData(
            season: "2026-2027", leagues: Fixtures.leagues,
            clubs: [
                Club(id: "ulm", name: "ratiopharm ulm", league: .bbl, venueId: "v",
                     website: URL(string: "https://www.ratiopharmulm.com"), ticketURL: URL(string: "https://tickets.ratiopharmulm.com")),
                Club(id: "jena", name: "Science City Jena", league: .bbl, venueId: "v2", website: URL(string: "https://www.baskets-jena.de")),
                Club(id: "none", name: "Ohne Links", league: .bbl, venueId: "v2", todo: true)
            ],
            venues: [venue, Venue(id: "v2", todo: true)]
        )
    }

    @Test func statusTexts() {
        #expect(GamePresentation.statusText(GameFactory.game("a", tipOff: now)) == "12:00")
        #expect(GamePresentation.statusText(GameFactory.game("a", tipOff: now, status: .live(period: 2, clock: "05:12"))) == "Q2 · 05:12")
        #expect(GamePresentation.statusText(GameFactory.game("a", tipOff: now, status: .live(period: 5, clock: nil))) == "Verlängerung")
        #expect(GamePresentation.statusText(GameFactory.game("a", tipOff: now, status: .halftime)) == "Halbzeit")
        #expect(GamePresentation.statusText(GameFactory.game("a", tipOff: now, status: .finished)) == "Endstand")
        #expect(GamePresentation.statusText(GameFactory.game("a", tipOff: now, status: .postponed)) == "Verlegt")
    }

    @Test func ticketLinkFallsBackToWebsite() throws {
        #expect(GamePresentation.ticketLink(for: data.club("ulm"))?.host == "tickets.ratiopharmulm.com")
        #expect(GamePresentation.ticketLink(for: data.club("jena"))?.host == "www.baskets-jena.de")
        #expect(GamePresentation.ticketLink(for: data.club("none")) == nil)
        #expect(GamePresentation.ticketLink(for: nil) == nil)
    }

    @Test func venueResolution() {
        let same = GameFactory.game("a", home: "ulm", tipOff: now, venueId: "v", providerVenueName: "Ratiopharm Arena")
        #expect(GameVenue.resolve(same, in: data) == .clubVenue(venue))
        let noProvider = GameFactory.game("a", home: "ulm", tipOff: now, venueId: "v")
        #expect(GameVenue.resolve(noProvider, in: data) == .clubVenue(venue))
        let other = GameFactory.game("a", home: "ulm", tipOff: now, venueId: "v", providerVenueName: "SAP Garden")
        #expect(GameVenue.resolve(other, in: data) == .differentVenue(providerName: "SAP Garden", clubVenue: venue))
        let unknownClub = GameFactory.game("a", tipOff: now, providerVenueName: "Halle X")
        #expect(GameVenue.resolve(unknownClub, in: data) == .differentVenue(providerName: "Halle X", clubVenue: nil))
        #expect(GameVenue.resolve(GameFactory.game("a", tipOff: now), in: data) == .unknown)
    }

    @Test func calendarDraft() {
        let game = GameFactory.game("a", home: "ulm", away: "jena", tipOff: now, venueId: "v")
        let draft = CalendarEventDraft(game: game, data: data)
        #expect(draft.title == "ratiopharm ulm – Science City Jena")
        #expect(draft.location == "ratiopharm arena, Europastraße 25, 89231 Neu-Ulm")
        #expect(draft.start == now)
        #expect(draft.end.timeIntervalSince(now) == 8100)
        #expect(draft.alarmOffset == -7200)
        #expect(draft.url?.host == "tickets.ratiopharmulm.com")
    }

    @Test func calendarDraftWithUnknownTeams() {
        let game = GameFactory.game("a", home: "apiBasketball:1", away: "apiBasketball:2", tipOff: now)
        let draft = CalendarEventDraft(game: game, data: data)
        #expect(draft.title == "APIBASKETBALL:1 – APIBASKETBALL:2")
        #expect(draft.location == nil)
    }
}

struct MockProviderTests {
    @Test func generatesLiveFinishedAndUpcomingGames() async throws {
        let clubs = (1...4).map { Club(id: "c\($0)", name: "Club \($0)", league: .bbl, venueId: "v", todo: true) }
        let provider = MockGameDataProvider(clubs: clubs, referenceDate: GameFactory.now, now: { GameFactory.now })
        let games = try await provider.schedule(league: .bbl, season: "2026-2027")
        #expect(games.count == 12)
        #expect(games.contains { $0.status.isLive })
        #expect(games.filter { $0.status == .finished }.allSatisfy { $0.homeScore != $0.awayScore })
        #expect(try await provider.liveGames(leagues: [.bbl]).count == 1)
        let table = try await provider.standings(league: .bbl, season: "2026-2027")
        #expect(table.map(\.position) == [1, 2, 3, 4])
        #expect(table.allSatisfy { $0.played == 3 })
        #expect(try await provider.schedule(league: .proB, season: "x").isEmpty)
    }
}
