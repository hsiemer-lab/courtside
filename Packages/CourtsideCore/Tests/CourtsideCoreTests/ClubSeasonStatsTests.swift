import Foundation
import Testing
@testable import CourtsideCore

struct ClubSeasonStatsTests {
    let now = GameFactory.now

    func game(_ id: String, home: String, away: String, _ homeScore: Int, _ awayScore: Int, daysAgo: Double, status: GameStatus = .finished) -> Game {
        Game(
            id: id, league: .bbl, season: "2026-2027", round: 1, homeClubId: home, awayClubId: away,
            homeTeamName: home, awayTeamName: away, tipOff: now - daysAgo * GameFactory.day, venueId: nil,
            status: status, homeScore: homeScore, awayScore: awayScore, lastUpdated: now
        )
    }

    @Test func computesRecordSplitsAveragesFormAndStreak() {
        let games = [
            game("1", home: "c", away: "x", 90, 80, daysAgo: 1),   // home win (latest)
            game("2", home: "y", away: "c", 70, 75, daysAgo: 8),   // away win
            game("3", home: "c", away: "z", 60, 66, daysAgo: 15),  // home loss
            game("4", home: "x", away: "c", 88, 77, daysAgo: 22),  // away loss
            game("5", home: "c", away: "y", 101, 99, daysAgo: 29), // home win
            game("6", home: "z", away: "c", 50, 70, daysAgo: 36),  // away win
            game("live", home: "c", away: "x", 40, 41, daysAgo: 0, status: .live(period: 2, clock: nil)),
            game("other", home: "x", away: "y", 1, 2, daysAgo: 3)
        ]
        let stats = ClubSeasonStats.compute(clubId: "c", games: games, standings: [
            StandingRow(position: 4, clubId: "c", teamName: "C", played: 6, wins: 4, losses: 2, pointsFor: 0, pointsAgainst: 0)
        ])
        #expect(stats.played == 6)
        #expect(stats.wins == 4 && stats.losses == 2)
        #expect(stats.homeWins == 2 && stats.homeLosses == 1)
        #expect(stats.awayWins == 2 && stats.awayLosses == 1)
        #expect(stats.pointsFor == 90 + 75 + 60 + 77 + 101 + 70)
        #expect(stats.pointsAgainst == 80 + 70 + 66 + 88 + 99 + 50)
        #expect(stats.form == [.win, .win, .loss, .loss, .win])
        #expect(stats.streak == 2)
        #expect(stats.streakText == "2 Siege in Folge")
        #expect(stats.winPercentage == 67)
        #expect(stats.position == 4)
        #expect(abs((stats.pointsPerGame ?? 0) - 78.83) < 0.01)
    }

    @Test func emptyAndLosingStreak() {
        let empty = ClubSeasonStats.compute(clubId: "c", games: [])
        #expect(empty.played == 0 && empty.pointsPerGame == nil && empty.streakText == nil && empty.form.isEmpty)
        let losing = ClubSeasonStats.compute(clubId: "c", games: [
            game("1", home: "c", away: "x", 70, 80, daysAgo: 1),
            game("2", home: "x", away: "c", 90, 80, daysAgo: 2),
            game("3", home: "c", away: "x", 99, 80, daysAgo: 3)
        ])
        #expect(losing.streak == -2)
        #expect(losing.streakText == "2 Niederlagen in Folge")
    }
}
