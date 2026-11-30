import Foundation

/// Deterministic, clearly fictional game data for previews, tests and the demo mode.
/// Uses the clubs from the master data but invents fixtures and scores.
public struct MockGameDataProvider: GameDataProvider {
    public static let idPrefix = "mock-"

    private let clubs: [Club]
    private let referenceDate: Date
    private let now: @Sendable () -> Date

    /// Duration of the simulated live game until it is finished.
    public static let liveDuration: TimeInterval = 15 * 60

    /// - Parameters:
    ///   - referenceDate: "now" for the generated fixtures (today has a live game).
    ///   - now: Clock for the simulated live game, which scores every 20 seconds and ends
    ///     after `liveDuration`.
    public init(clubs: [Club], referenceDate: Date, now: @escaping @Sendable () -> Date = { Date() }) {
        self.clubs = clubs
        self.referenceDate = referenceDate
        self.now = now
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
                    let live = Self.simulatedLive(elapsed: max(0, now().timeIntervalSince(referenceDate)))
                    status = live.status
                    periods = live.periods
                    homeScore = periods.reduce(0) { $0 + $1.home }
                    awayScore = periods.reduce(0) { $0 + $1.away }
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
                    lastUpdated: round == 4 && pair == 0 ? now() : referenceDate
                ))
            }
        }
        return games
    }

    /// Live game in the third and fourth quarter: a basket every 20 seconds.
    static func simulatedLive(elapsed: TimeInterval) -> (status: GameStatus, periods: [PeriodScore]) {
        let clamped = min(elapsed, liveDuration)
        let baskets = Int(clamped / 20)
        let homeBaskets = (baskets + 1) / 2
        let awayBaskets = baskets / 2
        let half = Int(liveDuration / 2 / 20)
        let q3Home = 12 + 2 * min(homeBaskets, (half + 1) / 2)
        let q3Away = 9 + 2 * min(awayBaskets, half / 2)
        let q4Home = 2 * max(0, homeBaskets - (half + 1) / 2)
        let q4Away = 2 * max(0, awayBaskets - half / 2) + (baskets % 5 == 4 ? 1 : 0)
        var periods = [
            PeriodScore(period: 1, home: 21, away: 18),
            PeriodScore(period: 2, home: 17, away: 22),
            PeriodScore(period: 3, home: q3Home, away: q3Away)
        ]
        let inFourth = clamped >= liveDuration / 2
        if inFourth {
            periods.append(PeriodScore(period: 4, home: q4Home, away: q4Away))
        }
        if elapsed >= liveDuration {
            return (.finished, periods)
        }
        let quarterLeft = liveDuration / 2 - clamped.truncatingRemainder(dividingBy: liveDuration / 2)
        let clock = String(format: "%02d:%02d", Int(quarterLeft) / 60, Int(quarterLeft) % 60)
        return (.live(period: inFourth ? 4 : 3, clock: clock), periods)
    }
}

extension MockGameDataProvider: PlayerDataProvider {
    public func roster(league: LeagueID, clubId: String, season: String) async throws -> [Player] {
        let positions = ["Guard", "Guard", "Forward", "Forward", "Center"]
        return (1...10).map { index in
            Player(id: "\(clubId)-p\(index)", name: "Demo-Spieler \(index)", number: String(index * 3 % 50),
                   position: positions[index % positions.count], country: "Germany", age: 19 + index)
        }
    }

    public func boxScore(game: Game) async throws -> BoxScore {
        guard game.league.hasBoxScores, let homeTotal = game.homeScore, let awayTotal = game.awayScore else {
            return BoxScore(gameId: game.id, players: [], teams: [], fetchedAt: now())
        }
        func players(_ clubId: String, total: Int) -> [PlayerGameStats] {
            let shares = [24, 18, 15, 12, 10, 8, 6, 4, 3]
            var remaining = total
            return shares.enumerated().map { index, share in
                let points = index == shares.count - 1 ? max(remaining, 0) : min(remaining, total * share / 100)
                remaining -= points
                return PlayerGameStats(
                    playerId: "\(clubId)-p\(index + 1)", name: "Demo-Spieler \(index + 1)", clubId: clubId,
                    isStarter: index < 5, minutes: index < 5 ? "28:00" : "12:00", points: points,
                    fieldGoals: ShotLine(made: points / 3, attempts: points / 2 + 2),
                    threePointers: ShotLine(made: points / 9, attempts: points / 6 + 1),
                    freeThrows: ShotLine(made: points % 3, attempts: points % 3 + 1),
                    rebounds: 2 + index % 4, assists: 1 + index % 3
                )
            }
        }
        func team(_ clubId: String, total: Int) -> TeamGameStats {
            TeamGameStats(
                clubId: clubId, fieldGoals: ShotLine(made: total / 3, attempts: total / 2 + 10),
                threePointers: ShotLine(made: total / 9, attempts: total / 4), freeThrows: ShotLine(made: total / 8, attempts: total / 6),
                rebounds: 34, offensiveRebounds: 10, defensiveRebounds: 24, assists: 18, steals: 6, blocks: 3, turnovers: 12,
                fouls: 14 + total % 7
            )
        }
        return BoxScore(
            gameId: game.id,
            players: players(game.homeClubId, total: homeTotal) + players(game.awayClubId, total: awayTotal),
            teams: [team(game.homeClubId, total: homeTotal), team(game.awayClubId, total: awayTotal)],
            fetchedAt: now()
        )
    }
}
