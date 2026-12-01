import Foundation
import Testing
@testable import CourtsideCore

final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    private var headers: [[String: String]] = []

    func record(_ url: URL, _ header: [String: String]) {
        lock.lock(); defer { lock.unlock() }
        urls.append(url)
        headers.append(header)
    }

    private var bodies: [Data] = []

    func recordBody(_ body: Data) {
        lock.lock(); defer { lock.unlock() }
        bodies.append(body)
    }

    var recordedBodies: [Data] { lock.lock(); defer { lock.unlock() }; return bodies }

    var recordedURLs: [URL] { lock.lock(); defer { lock.unlock() }; return urls }
    var recordedHeaders: [[String: String]] { lock.lock(); defer { lock.unlock() }; return headers }
}

struct StubHTTPClient: HTTPClient {
    let recorder = RequestRecorder()
    let handler: @Sendable (URL) throws -> (Data, Int)

    func get(_ url: URL, headers: [String: String]) async throws -> (data: Data, status: Int) {
        recorder.record(url, headers)
        let (data, status) = try handler(url)
        return (data, status)
    }

    func post(_ url: URL, body: Data, headers: [String: String]) async throws -> (data: Data, status: Int) {
        recorder.record(url, headers)
        recorder.recordBody(body)
        let (data, status) = try handler(url)
        return (data, status)
    }

    static func fixture(_ name: String, status: Int = 200) -> StubHTTPClient {
        StubHTTPClient { _ in (try loadFixture(name), status) }
    }
}

func loadFixture(_ name: String, ext: String = "json") throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: ext, subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

struct APIBasketballProviderTests {
    static let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)

    let clubs = [
        Club(id: "bbl-ulm", name: "ratiopharm ulm", league: .bbl, venueId: "venue-ulm", providerIds: ["apiBasketball": 533]),
        Club(id: "bbl-chemnitz", name: "NINERS Chemnitz", league: .bbl, venueId: "venue-chemnitz", providerIds: ["apiBasketball": 550]),
        Club(id: "dbbl1-freiburg", name: "Eisvögel USC Freiburg", league: .dbbl1, venueId: "venue-freiburg", providerIds: ["apiBasketball": 537])
    ]

    func provider(_ http: StubHTTPClient, key: String = "test-key") -> APIBasketballProvider {
        APIBasketballProvider(apiKey: key, clubs: clubs, http: http, now: { Self.fetchedAt })
    }

    @Test func mapsScheduleWithClubsQuartersAndStatus() async throws {
        let http = StubHTTPClient.fixture("apib-games-bbl")
        let games = try await provider(http).schedule(league: .bbl, season: "2023-2024")
        #expect(games.count == 3)

        let first = try #require(games.first { $0.id == "apib-354355" })
        #expect(first.league == .bbl)
        #expect(first.season == "2023-2024")
        #expect(first.round == 1)
        #expect(first.homeClubId == "bbl-ulm")
        #expect(first.awayClubId == "bbl-chemnitz")
        #expect(first.venueId == "venue-ulm")
        #expect(first.providerVenueName == "Ratiopharm Arena")
        #expect(first.tipOff == Date(timeIntervalSince1970: 1_695_837_600))
        #expect(BerlinTime.time(first.tipOff) == "20:00")
        #expect(first.status == .finished)
        #expect(first.homeScore == 90 && first.awayScore == 85)
        #expect(first.periodScores.map(\.home) == [31, 20, 13, 26])
        #expect(first.lastUpdated == Self.fetchedAt)

        // Unknown teams keep the provider name and get a provider-scoped id.
        let vechta = try #require(games.first { $0.id == "apib-354358" })
        #expect(vechta.homeClubId == "apiBasketball:534")
        #expect(vechta.homeTeamName == "Vechta")
        #expect(vechta.venueId == nil)

        let overtime = try #require(games.first { $0.id == "apib-369998" })
        #expect(overtime.periodScores.last == PeriodScore(period: 5, home: 29, away: 20))
        #expect(GamePresentation.statusText(overtime) == "Endstand n. V.")
    }

    @Test func sendsKeyLeagueSeasonAndTimezone() async throws {
        let http = StubHTTPClient.fixture("apib-games-bbl")
        _ = try await provider(http).schedule(league: .proA, season: "2026-2027")
        let url = try #require(http.recorder.recordedURLs.first)
        #expect(url.absoluteString == "https://v1.basketball.api-sports.io/games?league=42&season=2026-2027&timezone=Europe/Berlin")
        #expect(http.recorder.recordedHeaders.first?["x-apisports-key"] == "test-key")
    }

    @Test func gamesOnDayFiltersLeagues() async throws {
        let http = StubHTTPClient.fixture("apib-games-date")
        let day = Date(timeIntervalSince1970: 1_796_000_000)
        let dbbl = try await provider(http).games(on: day, leagues: [.dbbl1])
        #expect(dbbl.count == 3)
        #expect(dbbl.allSatisfy { $0.league == .dbbl1 })
        #expect(dbbl.contains { $0.homeClubId == "dbbl1-freiburg" })
        let none = try await provider(http).games(on: day, leagues: [.bbl])
        #expect(none.isEmpty)
        let url = try #require(http.recorder.recordedURLs.first)
        #expect(url.query?.contains("date=\(BerlinTime.isoDay(day))") == true)
    }

    @Test func mapsStandings() async throws {
        let rows = try await provider(.fixture("apib-standings-bbl")).standings(league: .bbl, season: "2023-2024")
        #expect(rows.count == 3)
        let first = try #require(rows.first)
        #expect(first.position == 1)
        #expect(first.teamName == "Bayern")
        #expect(first.played == 34 && first.wins == 28 && first.losses == 6)
        #expect(first.pointsFor == 2989 && first.pointsAgainst == 2584)
        #expect(first.pointDifference == 405)
    }

    @Test func providerErrorIsReported() async throws {
        await #expect(throws: GameDataError.provider(message: "Free plans do not have access to this season, try from 2022 to 2024.")) {
            _ = try await provider(.fixture("apib-error-plan")).schedule(league: .bbl, season: "2026-2027")
        }
    }

    @Test func missingKeyMakesNoRequest() async throws {
        let http = StubHTTPClient.fixture("apib-games-bbl")
        await #expect(throws: GameDataError.missingAPIKey) {
            _ = try await provider(http, key: "").schedule(league: .bbl, season: "2026-2027")
        }
        #expect(http.recorder.recordedURLs.isEmpty)
    }

    @Test func httpAndDecodingErrors() async throws {
        await #expect(throws: GameDataError.http(status: 429)) {
            _ = try await provider(.fixture("apib-games-bbl", status: 429)).schedule(league: .bbl, season: "x")
        }
        let garbage = StubHTTPClient { _ in (Data("<html>".utf8), 200) }
        await #expect(throws: GameDataError.self) {
            _ = try await provider(garbage).schedule(league: .bbl, season: "x")
        }
    }

    @Test func gameByIdUsesProviderId() async throws {
        let http = StubHTTPClient.fixture("apib-games-bbl")
        let game = try await provider(http).game(id: "apib-354355")
        #expect(game.id == "apib-354355")
        #expect(http.recorder.recordedURLs.first?.query?.contains("id=354355") == true)
        await #expect(throws: GameDataError.notFound) {
            _ = try await provider(http).game(id: "mock-1")
        }
    }

    @Test(arguments: [
        ("NS", GameStatus.scheduled),
        ("Q1", .live(period: 1, clock: "7")),
        ("Q4", .live(period: 4, clock: "7")),
        ("OT", .live(period: 5, clock: "7")),
        ("HT", .halftime),
        ("FT", .finished),
        ("AOT", .finished),
        ("POST", .postponed),
        ("CANC", .cancelled),
        ("XYZ", .scheduled)
    ])
    func statusMapping(short: String, expected: GameStatus) {
        let score = APIBGame.Score(quarter1: 20, quarter2: 18, quarter3: nil, quarter4: nil, overTime: nil, total: 38)
        #expect(APIBasketballMapper.status(short: short, timer: "7", home: score) == expected)
    }

    @Test func breakTimeUsesPlayedQuarters() {
        let score = APIBGame.Score(quarter1: 20, quarter2: 18, quarter3: 25, quarter4: nil, overTime: nil, total: 63)
        #expect(APIBasketballMapper.status(short: "BT", timer: nil, home: score) == .live(period: 3, clock: nil))
    }
}
