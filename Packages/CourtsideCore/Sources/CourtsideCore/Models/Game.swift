import Foundation

public enum GameStatus: Codable, Sendable, Hashable {
    case scheduled
    case live(period: Int, clock: String?)
    case halftime
    case finished
    case postponed
    case cancelled

    /// The game is being played right now.
    public var isLive: Bool {
        switch self {
        case .live, .halftime: true
        default: false
        }
    }

    /// No further updates are expected for this game.
    public var isOver: Bool {
        switch self {
        case .finished, .cancelled: true
        default: false
        }
    }
}

/// Points of one period. Periods 1–4 are quarters, 5 is the (summed) overtime.
public struct PeriodScore: Codable, Sendable, Hashable {
    public let period: Int
    public let home: Int
    public let away: Int

    public init(period: Int, home: Int, away: Int) {
        self.period = period
        self.home = home
        self.away = away
    }

    public var isOvertime: Bool { period > 4 }
}

public struct Game: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let league: LeagueID
    public let season: String
    public let round: Int?
    /// Club ID from `clubs.json`, or `"<provider>:<teamId>"` if the team is unknown.
    public let homeClubId: String
    public let awayClubId: String
    /// Team names as delivered by the provider, used when the club is unknown.
    public let homeTeamName: String
    public let awayTeamName: String
    public let tipOff: Date
    /// Venue from `clubs.json` (the home club's arena).
    public let venueId: String?
    /// Venue name as delivered by the provider, if any.
    public let providerVenueName: String?
    public let status: GameStatus
    public let homeScore: Int?
    public let awayScore: Int?
    public let periodScores: [PeriodScore]
    public let lastUpdated: Date

    public init(
        id: String,
        league: LeagueID,
        season: String,
        round: Int?,
        homeClubId: String,
        awayClubId: String,
        homeTeamName: String,
        awayTeamName: String,
        tipOff: Date,
        venueId: String?,
        providerVenueName: String? = nil,
        status: GameStatus,
        homeScore: Int? = nil,
        awayScore: Int? = nil,
        periodScores: [PeriodScore] = [],
        lastUpdated: Date
    ) {
        self.id = id
        self.league = league
        self.season = season
        self.round = round
        self.homeClubId = homeClubId
        self.awayClubId = awayClubId
        self.homeTeamName = homeTeamName
        self.awayTeamName = awayTeamName
        self.tipOff = tipOff
        self.venueId = venueId
        self.providerVenueName = providerVenueName
        self.status = status
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.periodScores = periodScores
        self.lastUpdated = lastUpdated
    }

    public func involves(_ clubId: String) -> Bool {
        homeClubId == clubId || awayClubId == clubId
    }

    public func involvesAny(of clubIds: Set<String>) -> Bool {
        clubIds.contains(homeClubId) || clubIds.contains(awayClubId)
    }

    public var hasScore: Bool { homeScore != nil && awayScore != nil }
}

public struct StandingRow: Identifiable, Codable, Sendable, Hashable {
    public let position: Int
    public let clubId: String
    public let teamName: String
    public let stage: String?
    public let played: Int
    public let wins: Int
    public let losses: Int
    public let pointsFor: Int
    public let pointsAgainst: Int

    public var id: String { "\(stage ?? "")#\(position)#\(clubId)" }
    public var pointDifference: Int { pointsFor - pointsAgainst }

    public init(
        position: Int, clubId: String, teamName: String, stage: String? = nil,
        played: Int, wins: Int, losses: Int, pointsFor: Int, pointsAgainst: Int
    ) {
        self.position = position
        self.clubId = clubId
        self.teamName = teamName
        self.stage = stage
        self.played = played
        self.wins = wins
        self.losses = losses
        self.pointsFor = pointsFor
        self.pointsAgainst = pointsAgainst
    }
}
