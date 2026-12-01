import Foundation

/// Season figures of one club, computed from its finished games (no extra requests).
public struct ClubSeasonStats: Equatable, Sendable {
    public enum Result: Equatable, Sendable {
        case win
        case loss
    }

    public let played: Int
    public let wins: Int
    public let losses: Int
    public let homeWins: Int
    public let homeLosses: Int
    public let awayWins: Int
    public let awayLosses: Int
    public let pointsFor: Int
    public let pointsAgainst: Int
    /// Last five results, most recent first.
    public let form: [Result]
    /// Current streak: positive = wins in a row, negative = losses in a row.
    public let streak: Int
    public let position: Int?

    public var pointsPerGame: Double? { played > 0 ? Double(pointsFor) / Double(played) : nil }
    public var pointsAgainstPerGame: Double? { played > 0 ? Double(pointsAgainst) / Double(played) : nil }
    public var averageMargin: Double? { played > 0 ? Double(pointsFor - pointsAgainst) / Double(played) : nil }
    public var winPercentage: Int? { played > 0 ? Int((Double(wins) / Double(played) * 100).rounded()) : nil }

    /// e.g. "3 Siege in Folge", "2 Niederlagen in Folge"
    public var streakText: String? {
        switch streak {
        case 0: nil
        case 1: "1 Sieg"
        case -1: "1 Niederlage"
        case let n where n > 0: "\(n) Siege in Folge"
        default: "\(-streak) Niederlagen in Folge"
        }
    }

    public static func compute(clubId: String, games: [Game], standings: [StandingRow] = []) -> ClubSeasonStats {
        let finished = games
            .filter { $0.status == .finished && $0.involves(clubId) && $0.hasScore }
            .sorted { $0.tipOff > $1.tipOff }
        var wins = 0, losses = 0, homeWins = 0, homeLosses = 0, awayWins = 0, awayLosses = 0
        var pointsFor = 0, pointsAgainst = 0
        var results: [Result] = []
        for game in finished {
            guard let home = game.homeScore, let away = game.awayScore else { continue }
            let isHome = game.homeClubId == clubId
            let own = isHome ? home : away
            let other = isHome ? away : home
            pointsFor += own
            pointsAgainst += other
            let won = own > other
            results.append(won ? .win : .loss)
            if won { wins += 1 } else { losses += 1 }
            switch (isHome, won) {
            case (true, true): homeWins += 1
            case (true, false): homeLosses += 1
            case (false, true): awayWins += 1
            case (false, false): awayLosses += 1
            }
        }
        var streak = 0
        if let first = results.first {
            let length = results.prefix { $0 == first }.count
            streak = first == .win ? length : -length
        }
        return ClubSeasonStats(
            played: results.count, wins: wins, losses: losses,
            homeWins: homeWins, homeLosses: homeLosses, awayWins: awayWins, awayLosses: awayLosses,
            pointsFor: pointsFor, pointsAgainst: pointsAgainst,
            form: Array(results.prefix(5)), streak: streak,
            position: standings.first { $0.clubId == clubId }?.position
        )
    }
}
