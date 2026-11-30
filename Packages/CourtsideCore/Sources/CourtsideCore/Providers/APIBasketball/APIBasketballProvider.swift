import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// `GameDataProvider` backed by API-Basketball (v1.basketball.api-sports.io).
public struct APIBasketballProvider: GameDataProvider {
    public static let baseURL = URL(string: "https://v1.basketball.api-sports.io")

    private let apiKey: String
    private let http: any HTTPClient
    private let mapper: APIBasketballMapper
    private let now: @Sendable () -> Date

    public init(apiKey: String, clubs: [Club], http: any HTTPClient = URLSessionHTTPClient(), now: @escaping @Sendable () -> Date = { Date() }) {
        self.apiKey = apiKey
        self.http = http
        self.mapper = APIBasketballMapper(clubs: clubs)
        self.now = now
    }

    public func schedule(league: LeagueID, season: String) async throws -> [Game] {
        guard let leagueId = APIBasketballLeagues.ids[league] else { return [] }
        return try await fetchGames(["league": String(leagueId), "season": season])
    }

    public func games(on day: Date, leagues: Set<LeagueID>) async throws -> [Game] {
        let games = try await fetchGames(["date": BerlinTime.isoDay(day)])
        return games.filter { leagues.contains($0.league) }
    }

    public func liveGames(leagues: Set<LeagueID>) async throws -> [Game] {
        try await games(on: now(), leagues: leagues).filter { $0.status.isLive }
    }

    public func game(id: String) async throws -> Game {
        guard id.hasPrefix(APIBasketballMapper.gameIDPrefix) else { throw GameDataError.notFound }
        let providerId = String(id.dropFirst(APIBasketballMapper.gameIDPrefix.count))
        guard let game = try await fetchGames(["id": providerId]).first else { throw GameDataError.notFound }
        return game
    }

    public func standings(league: LeagueID, season: String) async throws -> [StandingRow] {
        guard let leagueId = APIBasketballLeagues.ids[league] else { return [] }
        let groups: [[APIBStanding]] = try await request("standings", ["league": String(leagueId), "season": season])
        return groups.flatMap { $0 }.map(mapper.standingRow)
    }

    // MARK: - Request

    private func fetchGames(_ query: [String: String]) async throws -> [Game] {
        var parameters = query
        parameters["timezone"] = BerlinTime.timeZoneIdentifier
        let dtos: [APIBGame] = try await request("games", parameters)
        let fetchedAt = now()
        return dtos.compactMap { mapper.game($0, fetchedAt: fetchedAt) }
    }

    private func request<Response: Decodable>(_ path: String, _ query: [String: String]) async throws -> Response {
        guard !apiKey.isEmpty else { throw GameDataError.missingAPIKey }
        guard let base = Self.baseURL,
              var components = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)
        else { throw GameDataError.network("invalid URL") }
        components.queryItems = query.keys.sorted().map { URLQueryItem(name: $0, value: query[$0]) }
        guard let url = components.url else { throw GameDataError.network("invalid URL") }

        let (data, status): (Data, Int)
        do {
            (data, status) = try await http.get(url, headers: ["x-apisports-key": apiKey])
        } catch let error as GameDataError {
            throw error
        } catch {
            throw GameDataError.network(String(describing: error))
        }
        guard (200..<300).contains(status) else { throw GameDataError.http(status: status) }

        let envelope: APIBEnvelope<Response>
        do {
            envelope = try JSONDecoder().decode(APIBEnvelope<Response>.self, from: data)
        } catch {
            // Error responses may carry `errors` with a non-decodable `response`.
            if let errors = try? JSONDecoder().decode(ErrorsOnly.self, from: data), let message = errors.errors.messages.first {
                throw GameDataError.provider(message: message)
            }
            throw GameDataError.decoding(String(describing: error))
        }
        if let message = envelope.errors.messages.first {
            throw GameDataError.provider(message: message)
        }
        return envelope.response
    }

    private struct ErrorsOnly: Decodable {
        let errors: APIBErrors
    }
}

extension APIBasketballProvider: PlayerDataProvider {
    public func roster(league: LeagueID, clubId: String, season: String) async throws -> [Player] {
        guard league.hasRosters, let teamId = mapper.teamId(forClub: clubId) else { return [] }
        let players: [APIBPlayer] = try await request("players", ["team": String(teamId), "season": season])
        return players.map(mapper.player).sorted {
            (Int($0.number ?? "") ?? 999, $0.name) < (Int($1.number ?? "") ?? 999, $1.name)
        }
    }

    public func boxScore(game: Game) async throws -> BoxScore {
        guard game.league.hasBoxScores, game.id.hasPrefix(APIBasketballMapper.gameIDPrefix) else {
            return BoxScore(gameId: game.id, players: [], teams: [], fetchedAt: now())
        }
        let providerId = String(game.id.dropFirst(APIBasketballMapper.gameIDPrefix.count))
        let players: [APIBPlayerStats] = try await request("games/statistics/players", ["id": providerId])
        let teams: [APIBTeamStats] = try await request("games/statistics/teams", ["id": providerId])
        return BoxScore(gameId: game.id, players: players.map(mapper.playerStats), teams: teams.map(mapper.teamStats), fetchedAt: now())
    }
}

/// `HTTPClient` using `URLSession`.
public struct URLSessionHTTPClient: HTTPClient {
    private let timeout: TimeInterval

    public init(timeout: TimeInterval = 20) {
        self.timeout = timeout
    }

    public func get(_ url: URL, headers: [String: String]) async throws -> (data: Data, status: Int) {
        try await send(url: url, method: "GET", body: nil, headers: headers)
    }

    public func post(_ url: URL, body: Data, headers: [String: String]) async throws -> (data: Data, status: Int) {
        try await send(url: url, method: "POST", body: body, headers: headers)
    }

    private func send(url: URL, method: String, body: Data?, headers: [String: String]) async throws -> (data: Data, status: Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = timeout
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}
