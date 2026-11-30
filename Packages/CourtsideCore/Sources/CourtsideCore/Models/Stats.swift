import Foundation

/// Made and attempted shots.
public struct ShotLine: Codable, Sendable, Hashable {
    public let made: Int
    public let attempts: Int

    public init(made: Int, attempts: Int) {
        self.made = made
        self.attempts = attempts
    }

    /// Percentage rounded to whole numbers, nil without attempts.
    public var percentage: Int? {
        attempts > 0 ? Int((Double(made) / Double(attempts) * 100).rounded()) : nil
    }

    /// e.g. "5/13"
    public var text: String { "\(made)/\(attempts)" }
}

public struct Player: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let number: String?
    public let position: String?
    public let country: String?
    public let age: Int?

    public init(id: String, name: String, number: String? = nil, position: String? = nil, country: String? = nil, age: Int? = nil) {
        self.id = id
        self.name = name
        self.number = number
        self.position = position
        self.country = country
        self.age = age
    }

    /// German label for the provider's position.
    public var positionLabel: String? {
        switch position?.lowercased() {
        case "guard": "Guard"
        case "forward": "Forward"
        case "center": "Center"
        case nil: nil
        default: position
        }
    }
}

public struct PlayerGameStats: Identifiable, Codable, Sendable, Hashable {
    public let playerId: String
    public let name: String
    public let clubId: String
    public let isStarter: Bool
    public let minutes: String?
    public let points: Int
    public let fieldGoals: ShotLine
    public let threePointers: ShotLine
    public let freeThrows: ShotLine
    public let rebounds: Int
    public let assists: Int

    public var id: String { "\(clubId)#\(playerId)" }

    public init(
        playerId: String, name: String, clubId: String, isStarter: Bool, minutes: String?, points: Int,
        fieldGoals: ShotLine, threePointers: ShotLine, freeThrows: ShotLine, rebounds: Int, assists: Int
    ) {
        self.playerId = playerId
        self.name = name
        self.clubId = clubId
        self.isStarter = isStarter
        self.minutes = minutes
        self.points = points
        self.fieldGoals = fieldGoals
        self.threePointers = threePointers
        self.freeThrows = freeThrows
        self.rebounds = rebounds
        self.assists = assists
    }
}

public struct TeamGameStats: Codable, Sendable, Hashable {
    public let clubId: String
    public let fieldGoals: ShotLine
    public let threePointers: ShotLine
    public let freeThrows: ShotLine
    public let rebounds: Int
    public let offensiveRebounds: Int?
    public let defensiveRebounds: Int?
    public let assists: Int
    public let steals: Int?
    public let blocks: Int?
    public let turnovers: Int?
    /// Team fouls of the whole game (the provider has no fouls per quarter or per player).
    public let fouls: Int?

    public init(
        clubId: String, fieldGoals: ShotLine, threePointers: ShotLine, freeThrows: ShotLine, rebounds: Int,
        offensiveRebounds: Int? = nil, defensiveRebounds: Int? = nil, assists: Int, steals: Int? = nil,
        blocks: Int? = nil, turnovers: Int? = nil, fouls: Int? = nil
    ) {
        self.clubId = clubId
        self.fieldGoals = fieldGoals
        self.threePointers = threePointers
        self.freeThrows = freeThrows
        self.rebounds = rebounds
        self.offensiveRebounds = offensiveRebounds
        self.defensiveRebounds = defensiveRebounds
        self.assists = assists
        self.steals = steals
        self.blocks = blocks
        self.turnovers = turnovers
        self.fouls = fouls
    }
}

public struct BoxScore: Codable, Sendable, Hashable {
    public let gameId: String
    public let players: [PlayerGameStats]
    public let teams: [TeamGameStats]
    public let fetchedAt: Date

    public init(gameId: String, players: [PlayerGameStats], teams: [TeamGameStats], fetchedAt: Date) {
        self.gameId = gameId
        self.players = players
        self.teams = teams
        self.fetchedAt = fetchedAt
    }

    public var isEmpty: Bool { players.isEmpty && teams.isEmpty }

    public func team(_ clubId: String) -> TeamGameStats? {
        teams.first { $0.clubId == clubId }
    }

    /// Players of one team: starters first, then by points.
    public func players(of clubId: String) -> [PlayerGameStats] {
        players.filter { $0.clubId == clubId }.sorted {
            $0.isStarter != $1.isStarter ? $0.isStarter : ($0.points, $1.name) > ($1.points, $0.name)
        }
    }

    /// Top scorer of a team.
    public func topScorer(of clubId: String) -> PlayerGameStats? {
        players.filter { $0.clubId == clubId }.max { $0.points < $1.points }
    }
}

/// Rosters and game statistics. Separate from `GameDataProvider` because not every source has them.
public protocol PlayerDataProvider: Sendable {
    func roster(league: LeagueID, clubId: String, season: String) async throws -> [Player]
    func boxScore(game: Game) async throws -> BoxScore
}

extension LeagueID {
    /// Leagues for which API-Basketball delivers game statistics (coverage 30.11.2026).
    public var hasBoxScores: Bool { self == .bbl }
    /// Leagues for which API-Basketball delivers rosters.
    public var hasRosters: Bool { self == .bbl || self == .proA }
}
