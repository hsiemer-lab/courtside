import Foundation

/// Routes requests to a provider per league (`[LeagueID: GameDataProvider]` from the plan),
/// so a league can later switch to another data source without touching the app.
public struct RoutedGameDataProvider: GameDataProvider {
    public struct Route: Sendable {
        public let provider: any GameDataProvider
        public let leagues: Set<LeagueID>

        public init(provider: any GameDataProvider, leagues: Set<LeagueID>) {
            self.provider = provider
            self.leagues = leagues
        }
    }

    private let routes: [Route]

    public init(_ routes: [Route]) {
        self.routes = routes
    }

    /// Leagues served by each route; a league listed in several routes uses the first one.
    private var assignments: [(provider: any GameDataProvider, leagues: Set<LeagueID>)] {
        var taken: Set<LeagueID> = []
        return routes.map { route in
            let leagues = route.leagues.subtracting(taken)
            taken.formUnion(leagues)
            return (route.provider, leagues)
        }
    }

    private func provider(for league: LeagueID) -> (any GameDataProvider)? {
        assignments.first { $0.leagues.contains(league) }?.provider
    }

    public func schedule(league: LeagueID, season: String) async throws -> [Game] {
        guard let provider = provider(for: league) else { return [] }
        return try await provider.schedule(league: league, season: season)
    }

    public func games(on day: Date, leagues: Set<LeagueID>) async throws -> [Game] {
        var result: [Game] = []
        for assignment in assignments {
            let requested = assignment.leagues.intersection(leagues)
            if !requested.isEmpty {
                result += try await assignment.provider.games(on: day, leagues: requested)
            }
        }
        return result
    }

    public func liveGames(leagues: Set<LeagueID>) async throws -> [Game] {
        var result: [Game] = []
        for assignment in assignments {
            let requested = assignment.leagues.intersection(leagues)
            if !requested.isEmpty {
                result += try await assignment.provider.liveGames(leagues: requested)
            }
        }
        return result
    }

    public func game(id: String) async throws -> Game {
        for assignment in assignments {
            do {
                return try await assignment.provider.game(id: id)
            } catch GameDataError.notFound {
                continue
            }
        }
        throw GameDataError.notFound
    }

    public func standings(league: LeagueID, season: String) async throws -> [StandingRow] {
        guard let provider = provider(for: league) else { return [] }
        return try await provider.standings(league: league, season: season)
    }
}

extension RoutedGameDataProvider: PlayerDataProvider {
    public func roster(league: LeagueID, clubId: String, season: String) async throws -> [Player] {
        guard let provider = provider(for: league) as? any PlayerDataProvider else { return [] }
        return try await provider.roster(league: league, clubId: clubId, season: season)
    }

    public func boxScore(game: Game) async throws -> BoxScore {
        guard let provider = provider(for: game.league) as? any PlayerDataProvider else {
            return BoxScore(gameId: game.id, players: [], teams: [], fetchedAt: Date())
        }
        return try await provider.boxScore(game: game)
    }
}
