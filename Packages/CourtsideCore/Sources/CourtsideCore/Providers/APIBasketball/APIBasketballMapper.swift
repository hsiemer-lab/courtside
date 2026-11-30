import Foundation

/// League IDs at API-Basketball (verified 30.11.2026, see docs/data-sources.md).
public enum APIBasketballLeagues {
    public static let ids: [LeagueID: Int] = [.bbl: 40, .dbbl1: 41, .proA: 42, .proB: 43]

    public static func league(for providerId: Int) -> LeagueID? {
        ids.first { $0.value == providerId }?.key
    }
}

/// Maps API-Basketball responses to own models using the team IDs stored in `clubs.json`.
struct APIBasketballMapper: Sendable {
    static let providerKey = "apiBasketball"
    static let gameIDPrefix = "apib-"

    private let clubsByTeamId: [Int: Club]

    init(clubs: [Club]) {
        var index: [Int: Club] = [:]
        for club in clubs {
            if let teamId = club.providerIds[Self.providerKey] {
                index[teamId] = club
            }
        }
        clubsByTeamId = index
    }

    func teamId(forClub clubId: String) -> Int? {
        clubsByTeamId.first { $0.value.id == clubId }?.key
    }

    func player(_ dto: APIBPlayer) -> Player {
        Player(
            id: String(dto.id), name: dto.name,
            number: dto.number?.value.flatMap { $0.isEmpty ? nil : $0 },
            position: dto.position, country: dto.country, age: dto.age
        )
    }

    static func shots(_ dto: APIBShots?) -> ShotLine {
        ShotLine(made: dto?.total ?? 0, attempts: dto?.attempts ?? 0)
    }

    func playerStats(_ dto: APIBPlayerStats) -> PlayerGameStats {
        PlayerGameStats(
            playerId: String(dto.player.id), name: dto.player.name, clubId: clubId(forTeam: dto.team.id),
            isStarter: dto.type == "starters", minutes: dto.minutes, points: dto.points ?? 0,
            fieldGoals: Self.shots(dto.fieldGoals), threePointers: Self.shots(dto.threepointGoals),
            freeThrows: Self.shots(dto.freethrowsGoals), rebounds: dto.rebounds?.total ?? 0, assists: dto.assists ?? 0
        )
    }

    func teamStats(_ dto: APIBTeamStats) -> TeamGameStats {
        TeamGameStats(
            clubId: clubId(forTeam: dto.team.id), fieldGoals: Self.shots(dto.fieldGoals),
            threePointers: Self.shots(dto.threepointGoals), freeThrows: Self.shots(dto.freethrowsGoals),
            rebounds: dto.rebounds?.total ?? 0, offensiveRebounds: dto.rebounds?.offence,
            defensiveRebounds: dto.rebounds?.defense, assists: dto.assists ?? 0, steals: dto.steals,
            blocks: dto.blocks, turnovers: dto.turnovers, fouls: dto.personalFouls
        )
    }

    func clubId(forTeam teamId: Int) -> String {
        clubsByTeamId[teamId]?.id ?? "\(Self.providerKey):\(teamId)"
    }

    func game(_ dto: APIBGame, fetchedAt: Date) -> Game? {
        guard let league = APIBasketballLeagues.league(for: dto.league.id) else { return nil }
        let homeClub = clubsByTeamId[dto.teams.home.id]
        let home = dto.scores.home
        let away = dto.scores.away
        return Game(
            id: Self.gameIDPrefix + String(dto.id),
            league: league,
            season: dto.league.season?.value ?? "",
            round: dto.week?.value.flatMap { Int($0) },
            homeClubId: clubId(forTeam: dto.teams.home.id),
            awayClubId: clubId(forTeam: dto.teams.away.id),
            homeTeamName: dto.teams.home.name,
            awayTeamName: dto.teams.away.name,
            tipOff: Date(timeIntervalSince1970: TimeInterval(dto.timestamp)),
            venueId: homeClub?.venueId,
            providerVenueName: dto.venue.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 },
            status: Self.status(short: dto.status.short, timer: dto.status.timer?.value, home: home),
            homeScore: home.total,
            awayScore: away.total,
            periodScores: Self.periodScores(home: home, away: away),
            lastUpdated: fetchedAt
        )
    }

    func standingRow(_ dto: APIBStanding) -> StandingRow {
        StandingRow(
            position: dto.position,
            clubId: clubId(forTeam: dto.team.id),
            teamName: dto.team.name,
            stage: dto.stage,
            played: dto.games.played ?? 0,
            wins: dto.games.win.total ?? 0,
            losses: dto.games.lose.total ?? 0,
            pointsFor: dto.points.for ?? 0,
            pointsAgainst: dto.points.against ?? 0
        )
    }

    /// Status codes as documented by API-Basketball: NS, Q1–Q4, OT, BT, HT, FT, AOT, POST,
    /// CANC, SUSP, AWD, ABD.
    static func status(short: String, timer: String?, home: APIBGame.Score) -> GameStatus {
        let clock = timer.flatMap { $0.isEmpty ? nil : $0 }
        switch short.uppercased() {
        case "Q1": return .live(period: 1, clock: clock)
        case "Q2": return .live(period: 2, clock: clock)
        case "Q3": return .live(period: 3, clock: clock)
        case "Q4": return .live(period: 4, clock: clock)
        case "OT": return .live(period: 5, clock: clock)
        case "BT":
            let played = [home.quarter1, home.quarter2, home.quarter3, home.quarter4].compactMap { $0 }.count
            return .live(period: max(played, 1), clock: nil)
        case "HT": return .halftime
        case "FT", "AOT", "AWD": return .finished
        case "POST", "SUSP": return .postponed
        case "CANC", "ABD": return .cancelled
        default: return .scheduled
        }
    }

    static func periodScores(home: APIBGame.Score, away: APIBGame.Score) -> [PeriodScore] {
        let pairs: [(Int, Int?, Int?)] = [
            (1, home.quarter1, away.quarter1),
            (2, home.quarter2, away.quarter2),
            (3, home.quarter3, away.quarter3),
            (4, home.quarter4, away.quarter4),
            (5, home.overTime, away.overTime)
        ]
        return pairs.compactMap { period, homePoints, awayPoints in
            guard let homePoints, let awayPoints else { return nil }
            return PeriodScore(period: period, home: homePoints, away: awayPoints)
        }
    }
}
