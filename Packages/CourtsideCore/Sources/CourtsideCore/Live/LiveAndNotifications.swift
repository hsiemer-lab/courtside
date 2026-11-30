import Foundation

/// When and how often live scores are fetched.
public enum LivePollingPolicy {
    /// Foreground interval while a game is running.
    public static let baseInterval: TimeInterval = 30
    public static let maxInterval: TimeInterval = 300
    /// Box scores cost two requests, so they are refreshed less often.
    public static let boxScoreInterval: TimeInterval = 60
    /// Polling starts this long before tip-off.
    public static let preGameWindow: TimeInterval = 15 * 60
    /// A game still marked "scheduled" this long after tip-off is assumed running (the
    /// provider may lag), after that it is ignored.
    public static let staleWindow: TimeInterval = 4 * 60 * 60

    /// Leagues with a game that is live or starts within 15 minutes. Empty means: no polling.
    public static func activeLeagues(games: [Game], now: Date) -> Set<LeagueID> {
        Set(games.filter { isActive($0, now: now) }.map(\.league))
    }

    public static func isActive(_ game: Game, now: Date) -> Bool {
        if game.status.isLive { return now.timeIntervalSince(game.tipOff) < staleWindow }
        guard game.status == .scheduled else { return false }
        let untilTipOff = game.tipOff.timeIntervalSince(now)
        return untilTipOff <= preGameWindow && -untilTipOff < staleWindow
    }

    /// Exponential backoff after failed requests: 30 s, 60 s, 120 s, 240 s, 300 s.
    public static func interval(consecutiveErrors: Int) -> TimeInterval {
        guard consecutiveErrors > 0 else { return baseInterval }
        return min(baseInterval * pow(2, Double(min(consecutiveErrors, 10))), maxInterval)
    }
}

public struct PlannedNotification: Equatable, Sendable, Identifiable {
    public let id: String
    /// Delivery time; nil means immediately.
    public let date: Date?
    public let title: String
    public let body: String
    public let gameId: String

    public init(id: String, date: Date?, title: String, body: String, gameId: String) {
        self.id = id
        self.date = date
        self.title = title
        self.body = body
        self.gameId = gameId
    }
}

public enum NotificationPlanner {
    /// iOS keeps at most 64 pending local notifications per app.
    public static let maxScheduled = 50

    /// "Spielbeginn" reminders at tip-off for upcoming games of the favorites.
    public static func tipOffReminders(games: [Game], favoriteClubIds: Set<String>, data: StaticData, now: Date) -> [PlannedNotification] {
        games
            .filter { $0.status == .scheduled && $0.tipOff > now && $0.involvesAny(of: favoriteClubIds) }
            .sorted { $0.tipOff < $1.tipOff }
            .prefix(maxScheduled)
            .map { game in
                let (home, away) = names(game, data)
                var parts = [data.league(game.league)?.shortName, "\(BerlinTime.time(game.tipOff)) Uhr"].compactMap { $0 }
                if case .clubVenue(let venue) = GameVenue.resolve(game, in: data), let name = venue.name {
                    parts.append(name)
                }
                return PlannedNotification(
                    id: "tipoff-\(game.id)", date: game.tipOff,
                    title: "Spielbeginn: \(home) – \(away)", body: parts.joined(separator: " · "), gameId: game.id
                )
            }
    }

    /// "Endstand" messages for favorite games that changed to finished between two states.
    /// Games unknown before are skipped, so a first load does not send old results.
    public static func finalResults(
        before: [String: Game], after: [Game], favoriteClubIds: Set<String>, data: StaticData, alreadyNotified: Set<String>
    ) -> [PlannedNotification] {
        after.compactMap { game in
            guard game.status == .finished, game.involvesAny(of: favoriteClubIds),
                  let previous = before[game.id], previous.status != .finished,
                  !alreadyNotified.contains(game.id),
                  let homeScore = game.homeScore, let awayScore = game.awayScore
            else { return nil }
            let (home, away) = names(game, data)
            let overtime = game.periodScores.contains(where: \.isOvertime) ? " (n. V.)" : ""
            return PlannedNotification(
                id: "final-\(game.id)", date: nil,
                title: "Endstand: \(home) \(homeScore):\(awayScore) \(away)",
                body: "\(data.league(game.league)?.shortName ?? "")\(overtime)".trimmingCharacters(in: .whitespaces),
                gameId: game.id
            )
        }
    }

    static func names(_ game: Game, _ data: StaticData) -> (String, String) {
        (GamePresentation.teamName(clubId: game.homeClubId, fallback: game.homeTeamName, in: data),
         GamePresentation.teamName(clubId: game.awayClubId, fallback: game.awayTeamName, in: data))
    }
}
