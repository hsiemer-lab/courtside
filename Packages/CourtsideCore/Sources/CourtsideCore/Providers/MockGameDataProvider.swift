import Foundation

/// Deterministic, clearly fictional game data for previews, tests and the demo mode.
/// Uses the clubs from the master data but invents fixtures and scores.
public struct MockGameDataProvider: GameDataProvider {
    public static let idPrefix = "mock-"

    private let clubs: [Club]
    private let referenceDate: Date

    /// - Parameter referenceDate: "now" for the generated fixtures (today has a live game).
    public init(clubs: [Club], referenceDate: Date) {
        self.clubs = clubs
        self.referenceDate = referenceDate
    }

    public func schedule(league: LeagueID, season: String) async throws -> [Game] {
        fixtures(league: league, season: season)
    }

    public func games(on day: Date, leagues: Set<LeagueID>) async throws -> [Game] {
        leagues.flatMap { fixtures(league: $0, season: "") }.filter { BerlinTime.isSameDay($0.tipOff, day) }
    }

    public func liveGames(leagues: Set<LeagueID>) async throws -> [Game] {
        leagues.flatMap { fixtures(league: $0, season: "") }.filter { $0.status.isLive }
    }

    public func game(id: String) async throws -> Game {
        for league in LeagueID.allCases {
            if let game = fixtures(league: league, season: "").first(where: { $0.id == id }) {
                return game
            }
        }
        throw GameDataError.notFound
    }

    public func standings(league: LeagueID, season: String) async throws -> [StandingRow] {
        table(league: league, season: season)
    }

    /// All generated games and tables at once, for SwiftUI previews.
    public func snapshot(season: String) -> (games: [Game], standings: [LeagueID: [StandingRow]]) {
        var standings: [LeagueID: [StandingRow]] = [:]
        for league in LeagueID.allCases {
            standings[league] = table(league: league, season: season)
        }
        return (LeagueID.allCases.flatMap { fixtures(league: $0, season: season) }, standings)
    }

    func table(league: LeagueID, season: String) -> [StandingRow] {
        let finished = fixtures(league: league, season: season).filter { $0.status == .finished }
        var table: [String: (name: String, wins: Int, losses: Int, pf: Int, pa: Int)] = [:]
        for game in finished {
            guard let home = game.homeScore, let away = game.awayScore else { continue }
            var h = table[game.homeClubId] ?? (game.homeTeamName, 0, 0, 0, 0)
            var a = table[game.awayClubId] ?? (game.awayTeamName, 0, 0, 0, 0)
            h.pf += home; h.pa += away; a.pf += away; a.pa += home
            if home > away { h.wins += 1; a.losses += 1 } else { a.wins += 1; h.losses += 1 }
            table[game.homeClubId] = h
            table[game.awayClubId] = a
        }
        let sorted = table.sorted {
            ($0.value.wins, $0.value.pf - $0.value.pa, $1.key) > ($1.value.wins, $1.value.pf - $1.value.pa, $0.key)
        }
        return sorted.enumerated().map { index, entry in
            StandingRow(
                position: index + 1, clubId: entry.key, teamName: entry.value.name,
                played: entry.value.wins + entry.value.losses, wins: entry.value.wins,
                losses: entry.value.losses, pointsFor: entry.value.pf, pointsAgainst: entry.value.pa
            )
        }
    }

    /// Six rounds: rounds 1–3 in the past (finished), round 4 today (first game live),
    /// rounds 5–6 in the future.
    func fixtures(league: LeagueID, season: String) -> [Game] {
        let teams = clubs.filter { $0.league == league }.sorted { $0.id < $1.id }
        guard teams.count >= 2 else { return [] }
        let today = BerlinTime.startOfDay(referenceDate)
        var games: [Game] = []
        for round in 1...6 {
            let dayOffset = (round - 4) * 7
            let day = BerlinTime.calendar.date(byAdding: .day, value: dayOffset, to: today) ?? today
            for pair in 0..<(teams.count / 2) {
                let home = teams[(pair + round) % teams.count]
                let away = teams[(teams.count - 1 - pair + round) % teams.count]
                guard home.id != away.id else { continue }
                let tipOff = day.addingTimeInterval(TimeInterval(18 * 3600 + pair * 1800))
                let seed = abs((home.id + away.id + String(round)).unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) % 100_000 })
                let status: GameStatus
                var homeScore: Int?
                var awayScore: Int?
                var periods: [PeriodScore] = []
                if round < 4 {
                    status = .finished
                    periods = (1...4).map { PeriodScore(period: $0, home: 15 + (seed / $0) % 12, away: 14 + (seed / ($0 + 4)) % 12) }
                    homeScore = periods.reduce(0) { $0 + $1.home }
                    awayScore = periods.reduce(0) { $0 + $1.away }
                    if homeScore == awayScore {
                        periods.append(PeriodScore(period: 5, home: 9, away: 7))
                        homeScore = (homeScore ?? 0) + 9
                        awayScore = (awayScore ?? 0) + 7
                    }
                } else if round == 4 && pair == 0 {
                    status = .live(period: 3, clock: "04:12")
                    periods = [PeriodScore(period: 1, home: 21, away: 18), PeriodScore(period: 2, home: 17, away: 22), PeriodScore(period: 3, home: 12, away: 9)]
                    homeScore = 50
                    awayScore = 49
                } else {
                    status = .scheduled
                }
                games.append(Game(
                    id: "\(Self.idPrefix)\(league.rawValue)-\(round)-\(pair)",
                    league: league, season: season, round: round,
                    homeClubId: home.id, awayClubId: away.id,
                    homeTeamName: home.name, awayTeamName: away.name,
                    tipOff: tipOff, venueId: home.venueId, status: status,
                    homeScore: homeScore, awayScore: awayScore, periodScores: periods,
                    lastUpdated: referenceDate
                ))
            }
        }
        return games
    }
}
