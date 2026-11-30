import Foundation

/// What needs to be fetched from the provider.
public struct RefreshPlan: Equatable, Sendable {
    /// Leagues whose full season schedule is fetched.
    public var schedules: [LeagueID] = []
    /// Leagues whose standings are fetched.
    public var standings: [LeagueID] = []
    /// Days (start of day in Berlin) whose games are fetched to get pending results.
    public var resultDays: [Date] = []

    public init(schedules: [LeagueID] = [], standings: [LeagueID] = [], resultDays: [Date] = []) {
        self.schedules = schedules
        self.standings = standings
        self.resultDays = resultDays
    }

    public var isEmpty: Bool { schedules.isEmpty && standings.isEmpty && resultDays.isEmpty }
}

/// Decides which requests are needed, so the provider is called as little as possible:
/// - The season schedule of a league is loaded at most every 12 hours.
/// - Finished games are never fetched again.
/// - Games that have started but have no final result yet are updated with one request per day.
public enum RefreshPlanner {
    public static let scheduleMaxAge: TimeInterval = 12 * 60 * 60
    /// Games older than this without a result are not chased any more (e.g. postponed without new date).
    public static let pendingResultWindow: TimeInterval = 7 * 24 * 60 * 60

    public static func plan(
        leagues: Set<LeagueID>,
        lastScheduleFetch: [LeagueID: Date],
        lastStandingsFetch: [LeagueID: Date],
        games: [Game],
        now: Date,
        includeToday: Bool
    ) -> RefreshPlan {
        let ordered = LeagueID.allCases.filter { leagues.contains($0) }

        let schedules = ordered.filter { league in
            guard let last = lastScheduleFetch[league] else { return true }
            return now.timeIntervalSince(last) >= scheduleMaxAge || last > now
        }
        let scheduleSet = Set(schedules)

        var days: Set<Date> = []
        for game in games where leagues.contains(game.league) && !scheduleSet.contains(game.league) {
            let started = game.tipOff <= now
            let recent = now.timeIntervalSince(game.tipOff) <= pendingResultWindow
            if started && recent && !game.status.isOver && game.status != .postponed {
                days.insert(BerlinTime.startOfDay(game.tipOff))
            }
        }
        if includeToday {
            let today = BerlinTime.startOfDay(now)
            let hasGameToday = games.contains {
                leagues.contains($0.league) && !scheduleSet.contains($0.league) && BerlinTime.isSameDay($0.tipOff, now)
            }
            if hasGameToday {
                days.insert(today)
            }
        }

        let leaguesWithNewResults = Set(games.filter { days.contains(BerlinTime.startOfDay($0.tipOff)) }.map(\.league))
        let standings = ordered.filter { league in
            if scheduleSet.contains(league) || leaguesWithNewResults.contains(league) { return true }
            guard let last = lastStandingsFetch[league] else { return true }
            return now.timeIntervalSince(last) >= scheduleMaxAge
        }

        return RefreshPlan(schedules: schedules, standings: standings, resultDays: days.sorted())
    }
}

public enum GameMerger {
    /// Merges fetched games into the cached ones. A cached game is only replaced by a version
    /// that is at least as new.
    public static func merge(cached: [String: Game], incoming: [Game]) -> [String: Game] {
        var result = cached
        for game in incoming {
            if let existing = result[game.id], existing.lastUpdated > game.lastUpdated {
                continue
            }
            result[game.id] = game
        }
        return result
    }
}
