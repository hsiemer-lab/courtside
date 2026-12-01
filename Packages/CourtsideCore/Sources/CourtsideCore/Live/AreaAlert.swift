import Foundation

/// A game today near the user that the area alert would report.
public struct AreaAlertMatch: Identifiable, Equatable, Sendable {
    public let game: Game
    public let venue: Venue
    public let distanceKm: Double
    public let isFavorite: Bool

    public var id: String { game.id }
}

/// Content of the area alert notification, with the targets of its action buttons.
public struct AreaAlertNotification: Equatable, Sendable {
    public let title: String
    public let body: String
    /// Games contained in the notification (to mark them as reported).
    public let gameIds: [String]
    /// Game the action buttons refer to (the next one).
    public let primaryGameId: String
    /// Ticket shop, or the club website if there is no ticket shop.
    public let ticketURL: URL?
    /// True if `ticketURL` is a ticket shop, false if it is the club website.
    public let hasTicketShop: Bool
    public let directionsURL: URL?
}

public enum AreaAlertPlanner {
    /// Games must start at least this long after the check.
    public static let minimumLeadTime: TimeInterval = 60 * 60
    public static let radiusOptions = [25, 50, 75, 100]

    /// Today's games (Berlin day) near `location` that match the alert settings, sorted by
    /// tip-off and distance. `minimumLeadTime` 0 is used for the in-app card.
    public static func matches(
        games: [Game],
        data: StaticData,
        settings: AreaAlertSettings,
        favoriteClubIds: Set<String>,
        location: GeoPoint,
        now: Date,
        minimumLeadTime: TimeInterval = AreaAlertPlanner.minimumLeadTime
    ) -> [AreaAlertMatch] {
        let venues = Dictionary(data.venues.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return games.compactMap { game -> AreaAlertMatch? in
            guard game.status == .scheduled,
                  BerlinTime.isSameDay(game.tipOff, now),
                  game.tipOff.timeIntervalSince(now) >= minimumLeadTime
            else { return nil }
            let isFavorite = game.involvesAny(of: favoriteClubIds)
            guard settings.leagues.contains(game.league) || (settings.includeFavoritesAlways && isFavorite) else { return nil }
            guard let venueId = game.venueId, let venue = venues[venueId], let point = venue.geoPoint else { return nil }
            let distance = location.distanceKm(to: point)
            guard distance <= Double(settings.radiusKm) else { return nil }
            return AreaAlertMatch(game: game, venue: venue, distanceKm: distance, isFavorite: isFavorite)
        }
        .sorted { $0.game.tipOff == $1.game.tipOff ? $0.distanceKm < $1.distanceKm : $0.game.tipOff < $1.game.tipOff }
    }

    /// Key under which a reported game is stored: one report per game and Berlin day.
    public static func reportKey(gameId: String, now: Date) -> String {
        "\(BerlinTime.isoDay(now))|\(gameId)"
    }

    /// Matches that have not been reported today.
    public static func unreported(_ matches: [AreaAlertMatch], reportedKeys: Set<String>, now: Date) -> [AreaAlertMatch] {
        matches.filter { !reportedKeys.contains(reportKey(gameId: $0.game.id, now: now)) }
    }

    /// One notification for all new matches; nil if there are none.
    public static func notification(for matches: [AreaAlertMatch], data: StaticData) -> AreaAlertNotification? {
        guard let first = matches.first else { return nil }
        let homeClub = data.club(first.game.homeClubId)
        let ticketURL = GamePresentation.ticketLink(for: homeClub)
        let title: String
        let body: String
        if matches.count == 1 {
            title = "Heute in deiner Nähe 🏀"
            body = line(first, data: data, style: .single)
        } else {
            title = "\(matches.count) Spiele heute in deiner Nähe 🏀"
            var lines = matches.prefix(4).map { line($0, data: data, style: .list) }
            if matches.count > 4 {
                lines.append("… und \(matches.count - 4) weitere")
            }
            body = lines.joined(separator: "\n")
        }
        return AreaAlertNotification(
            title: title,
            body: body,
            gameIds: matches.map(\.game.id),
            primaryGameId: first.game.id,
            ticketURL: ticketURL,
            hasTicketShop: homeClub?.ticketURL != nil,
            directionsURL: GamePresentation.directionsURL(to: first.venue)
        )
    }

    enum LineStyle {
        case single
        case list
    }

    /// single: "ProA: Gladiators Trier – Gießen 46ers, 19:30 Uhr, SWT-Arena, 23 km"
    /// list:   "19:30 ProA: Gladiators Trier – Gießen 46ers (23 km)"
    static func line(_ match: AreaAlertMatch, data: StaticData, style: LineStyle) -> String {
        let game = match.game
        let league = data.league(game.league)?.shortName ?? ""
        let home = GamePresentation.teamName(clubId: game.homeClubId, fallback: game.homeTeamName, in: data)
        let away = GamePresentation.teamName(clubId: game.awayClubId, fallback: game.awayTeamName, in: data)
        let distance = NearbyFinder.distanceText(match.distanceKm)
        switch style {
        case .single:
            let parts = ["\(league): \(home) – \(away)", "\(BerlinTime.time(game.tipOff)) Uhr", match.venue.name, distance]
            return parts.compactMap { $0 }.joined(separator: ", ")
        case .list:
            return "\(BerlinTime.time(game.tipOff)) \(league): \(home) – \(away) (\(distance))"
        }
    }

    /// Next time the daily check is due: today at `hour` (Berlin) if still ahead, else tomorrow.
    public static func nextDailyCheck(hour: Int, now: Date) -> Date {
        let calendar = BerlinTime.calendar
        let today = calendar.startOfDay(for: now)
        let todayAtHour = calendar.date(byAdding: .hour, value: min(max(hour, 0), 23), to: today) ?? today
        if todayAtHour > now { return todayAtHour }
        return calendar.date(byAdding: .day, value: 1, to: todayAtHour) ?? todayAtHour
    }
}
