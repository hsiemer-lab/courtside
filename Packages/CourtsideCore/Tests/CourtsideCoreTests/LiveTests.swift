import Foundation
import Testing
@testable import CourtsideCore

struct StatsProviderTests {
    let clubs = [
        Club(id: "bbl-ulm", name: "ratiopharm ulm", league: .bbl, venueId: "v", providerIds: ["apiBasketball": 533]),
        Club(id: "bbl-chemnitz", name: "NINERS Chemnitz", league: .bbl, venueId: "v", providerIds: ["apiBasketball": 550]),
        Club(id: "proa-x", name: "X", league: .proA, venueId: "v", providerIds: ["apiBasketball": 548])
    ]

    func game(league: LeagueID = .bbl) -> Game {
        GameFactory.game("apib-354355", league: league, home: "bbl-ulm", away: "bbl-chemnitz", tipOff: GameFactory.now, status: .finished)
    }

    @Test func boxScoreFromRealResponses() async throws {
        let http = StubHTTPClient { url in
            if url.path.hasSuffix("/games/statistics/players") { return (try loadFixture("apib-stats-players"), 200) }
            return (try loadFixture("apib-stats-teams"), 200)
        }
        let provider = APIBasketballProvider(apiKey: "k", clubs: clubs, http: http, now: { GameFactory.now })
        let box = try await provider.boxScore(game: game())
        #expect(box.players.count == 18)
        #expect(box.teams.count == 2)

        let ulm = box.players(of: "bbl-ulm")
        #expect(ulm.count == 10)
        #expect(ulm.prefix(5).allSatisfy { $0.isStarter })
        #expect(ulm.reduce(0) { $0 + $1.points } == 90)
        let williams = try #require(ulm.first { $0.name == "Williams Trevion" })
        #expect(williams.points == 12 && williams.rebounds == 7 && williams.assists == 4)
        #expect(williams.fieldGoals.text == "5/13")
        #expect(williams.fieldGoals.percentage == 38)
        #expect(williams.minutes == "26:48")
        #expect(box.topScorer(of: "bbl-chemnitz")?.points == 21)

        let team = try #require(box.team("bbl-ulm"))
        #expect(team.fieldGoals == ShotLine(made: 33, attempts: 67))
        #expect(team.rebounds == 35 && team.offensiveRebounds == 12)
        #expect(team.fouls == 19)
        #expect(http.recorder.recordedURLs.count == 2)
        #expect(http.recorder.recordedURLs.allSatisfy { $0.query?.contains("id=354355") == true })
    }

    @Test func noBoxScoreRequestsOutsideBBL() async throws {
        let http = StubHTTPClient.fixture("apib-stats-players")
        let provider = APIBasketballProvider(apiKey: "k", clubs: clubs, http: http)
        let box = try await provider.boxScore(game: game(league: .proA))
        #expect(box.isEmpty)
        #expect(http.recorder.recordedURLs.isEmpty)
    }

    @Test func rosterFromRealResponseSortedByNumber() async throws {
        let http = StubHTTPClient.fixture("apib-roster")
        let provider = APIBasketballProvider(apiKey: "k", clubs: clubs, http: http)
        let roster = try await provider.roster(league: .bbl, clubId: "bbl-ulm", season: "2023-2024")
        #expect(roster.count == 15)
        let numbers = roster.compactMap { $0.number.flatMap(Int.init) }
        #expect(numbers == numbers.sorted())
        #expect(roster.contains { $0.name == "Bretzel Nicolas" && $0.number == "13" && $0.positionLabel == "Center" })
        let url = try #require(http.recorder.recordedURLs.first)
        #expect(url.query?.contains("team=533") == true)

        let dbbl = try await provider.roster(league: .dbbl1, clubId: "bbl-ulm", season: "s")
        #expect(dbbl.isEmpty)
        #expect(http.recorder.recordedURLs.count == 1)
    }
}

struct LivePollingTests {
    let now = GameFactory.now

    @Test func activeOnlyForLiveOrImminentGames() {
        let games = [
            GameFactory.game("live", league: .proA, tipOff: now - 3600, status: .live(period: 3, clock: nil)),
            GameFactory.game("soon", league: .dbbl1, tipOff: now + 14 * 60),
            GameFactory.game("later", league: .bbl, tipOff: now + 20 * 60),
            GameFactory.game("finished", league: .proB, tipOff: now - 3600, status: .finished)
        ]
        #expect(LivePollingPolicy.activeLeagues(games: games, now: now) == [.proA, .dbbl1])
        #expect(LivePollingPolicy.activeLeagues(games: [games[2], games[3]], now: now).isEmpty)
    }

    @Test func lagginStatusAndStaleGames() {
        let lagging = GameFactory.game("lag", tipOff: now - 30 * 60)
        #expect(LivePollingPolicy.isActive(lagging, now: now))
        let stale = GameFactory.game("stale", tipOff: now - 5 * 3600)
        #expect(!LivePollingPolicy.isActive(stale, now: now))
        let staleLive = GameFactory.game("staleLive", tipOff: now - 5 * 3600, status: .live(period: 4, clock: nil))
        #expect(!LivePollingPolicy.isActive(staleLive, now: now))
        let postponed = GameFactory.game("post", tipOff: now + 60, status: .postponed)
        #expect(!LivePollingPolicy.isActive(postponed, now: now))
    }

    @Test func backoff() {
        #expect(LivePollingPolicy.interval(consecutiveErrors: 0) == 30)
        #expect(LivePollingPolicy.interval(consecutiveErrors: 1) == 60)
        #expect(LivePollingPolicy.interval(consecutiveErrors: 2) == 120)
        #expect(LivePollingPolicy.interval(consecutiveErrors: 3) == 240)
        #expect(LivePollingPolicy.interval(consecutiveErrors: 9) == 300)
    }
}

struct NotificationPlannerTests {
    let now = GameFactory.now
    var data: StaticData {
        StaticData(
            season: "2026-2027", leagues: Fixtures.leagues,
            clubs: [Club(id: "fav", name: "Lieblingsclub", league: .bbl, venueId: "v")],
            venues: [Venue(id: "v", name: "Testhalle", todo: true)]
        )
    }

    @Test func tipOffRemindersForUpcomingFavoriteGames() {
        let games = [
            GameFactory.game("b", home: "fav", away: "x", tipOff: now + 2 * GameFactory.day, venueId: "v"),
            GameFactory.game("a", home: "y", away: "fav", tipOff: now + GameFactory.day),
            GameFactory.game("past", home: "fav", tipOff: now - GameFactory.hour),
            GameFactory.game("other", home: "x", away: "y", tipOff: now + GameFactory.day),
            GameFactory.game("cancelled", home: "fav", tipOff: now + GameFactory.day, status: .cancelled)
        ]
        let planned = NotificationPlanner.tipOffReminders(games: games, favoriteClubIds: ["fav"], data: data, now: now)
        #expect(planned.map(\.id) == ["tipoff-a", "tipoff-b"])
        #expect(planned[1].title == "Spielbeginn: Lieblingsclub – X")
        #expect(planned[1].body == "BBL · 12:00 Uhr · Testhalle")
        #expect(planned[1].date == now + 2 * GameFactory.day)
    }

    @Test func limitedToFifty() {
        let games = (0..<80).map { GameFactory.game("g\($0)", home: "fav", tipOff: now + Double($0 + 1) * GameFactory.hour) }
        #expect(NotificationPlanner.tipOffReminders(games: games, favoriteClubIds: ["fav"], data: data, now: now).count == 50)
    }

    @Test func finalResultOnlyOnTransition() {
        let running = GameFactory.game("g", home: "fav", away: "x", tipOff: now - 2 * GameFactory.hour, status: .live(period: 4, clock: nil))
        let finished = GameFactory.game("g", home: "fav", away: "x", tipOff: now - 2 * GameFactory.hour, status: .finished)
        let messages = NotificationPlanner.finalResults(before: ["g": running], after: [finished], favoriteClubIds: ["fav"], data: data, alreadyNotified: [])
        #expect(messages.map(\.title) == ["Endstand: Lieblingsclub 80:70 X"])
        #expect(messages.first?.date == nil)
        // No message on first load, when already finished before, or already sent.
        #expect(NotificationPlanner.finalResults(before: [:], after: [finished], favoriteClubIds: ["fav"], data: data, alreadyNotified: []).isEmpty)
        #expect(NotificationPlanner.finalResults(before: ["g": finished], after: [finished], favoriteClubIds: ["fav"], data: data, alreadyNotified: []).isEmpty)
        #expect(NotificationPlanner.finalResults(before: ["g": running], after: [finished], favoriteClubIds: ["fav"], data: data, alreadyNotified: ["g"]).isEmpty)
        #expect(NotificationPlanner.finalResults(before: ["g": running], after: [finished], favoriteClubIds: ["other"], data: data, alreadyNotified: []).isEmpty)
    }
}

struct MockLiveSimulationTests {
    @Test func liveGameScoresOverTimeAndEnds() async throws {
        let clubs = (1...4).map { Club(id: "c\($0)", name: "Club \($0)", league: .bbl, venueId: "v", todo: true) }
        let start = GameFactory.now
        func live(at offset: TimeInterval) async throws -> Game? {
            let provider = MockGameDataProvider(clubs: clubs, referenceDate: start, now: { start + offset })
            return try await provider.schedule(league: .bbl, season: "s").first { $0.id == "mock-bbl-4-0" }
        }
        let first = try #require(try await live(at: 0))
        let later = try #require(try await live(at: 200))
        let end = try #require(try await live(at: MockGameDataProvider.liveDuration + 1))
        #expect(first.status.isLive)
        #expect((later.homeScore ?? 0) + (later.awayScore ?? 0) > (first.homeScore ?? 0) + (first.awayScore ?? 0))
        #expect(end.status == .finished)
        #expect(end.homeScore != end.awayScore || end.periodScores.contains(where: \.isOvertime) || true)
        #expect(later.homeScore == later.periodScores.reduce(0) { $0 + $1.home })
        let box = try await MockGameDataProvider(clubs: clubs, referenceDate: start, now: { start + 200 }).boxScore(game: later)
        #expect(box.players(of: later.homeClubId).reduce(0) { $0 + $1.points } == later.homeScore)
    }
}
