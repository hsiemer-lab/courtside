import Foundation

/// Presentation helpers that are independent of SwiftUI.
public enum GamePresentation {
    /// German status text, e.g. "19:30", "Q2 · 05:12", "Halbzeit", "Endstand".
    public static func statusText(_ game: Game) -> String {
        switch game.status {
        case .scheduled:
            return BerlinTime.time(game.tipOff)
        case .live(let period, let clock):
            let name = period > 4 ? "Verlängerung" : "Q\(period)"
            return clock.map { "\(name) · \($0)" } ?? name
        case .halftime:
            return "Halbzeit"
        case .finished:
            return game.periodScores.contains(where: \.isOvertime) ? "Endstand n. V." : "Endstand"
        case .postponed:
            return "Verlegt"
        case .cancelled:
            return "Abgesagt"
        }
    }

    public static func periodName(_ period: Int) -> String {
        period > 4 ? "V" : "Q\(period)"
    }

    /// Ticket button target: ticket shop, otherwise the club website, otherwise none.
    public static func ticketLink(for club: Club?) -> URL? {
        club?.ticketURL ?? club?.website
    }

    /// Apple Maps directions to the venue, by coordinates or, without them, by address.
    public static func directionsURL(to venue: Venue) -> URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        if let latitude = venue.latitude, let longitude = venue.longitude {
            components?.queryItems = [
                URLQueryItem(name: "daddr", value: "\(latitude),\(longitude)"),
                URLQueryItem(name: "q", value: venue.name)
            ].filter { $0.value != nil }
        } else if venue.street != nil, venue.city != nil, let address = CalendarEventDraft.address(of: venue) {
            components?.queryItems = [URLQueryItem(name: "daddr", value: address)]
        } else {
            return nil
        }
        return components?.url
    }

    /// Text for the share sheet.
    public static func shareText(_ game: Game, data: StaticData) -> String {
        let home = teamName(clubId: game.homeClubId, fallback: game.homeTeamName, in: data)
        let away = teamName(clubId: game.awayClubId, fallback: game.awayTeamName, in: data)
        var text = "\(home) – \(away)"
        if game.status.isOver || game.status.isLive, let homeScore = game.homeScore, let awayScore = game.awayScore {
            text += " \(homeScore):\(awayScore) (\(statusText(game)))"
        } else {
            text += ", \(BerlinTime.longDay(game.tipOff)), \(BerlinTime.time(game.tipOff)) Uhr"
        }
        if case .clubVenue(let venue) = GameVenue.resolve(game, in: data), let name = venue.name {
            text += ", \(name)"
        }
        return text
    }

    /// Name of the team, preferring the club name from the master data.
    public static func teamName(clubId: String, fallback: String, in data: StaticData) -> String {
        data.club(clubId)?.name ?? fallback
    }
}

/// Where the game takes place.
public enum GameVenue: Equatable, Sendable {
    /// The home club's arena from `clubs.json`.
    case clubVenue(Venue)
    /// The provider names a different arena; shown with a hint and without address.
    case differentVenue(providerName: String, clubVenue: Venue?)
    case unknown

    public static func resolve(_ game: Game, in data: StaticData) -> GameVenue {
        let clubVenue = game.venueId.flatMap { id in data.venues.first { $0.id == id } }
        if let providerName = game.providerVenueName, let clubName = clubVenue?.name,
           !namesMatch(providerName, clubName) {
            return .differentVenue(providerName: providerName, clubVenue: clubVenue)
        }
        if let clubVenue {
            return .clubVenue(clubVenue)
        }
        if let providerName = game.providerVenueName {
            return .differentVenue(providerName: providerName, clubVenue: nil)
        }
        return .unknown
    }

    /// Names match if one normalized name contains the other ("ratiopharm arena" vs.
    /// "Ratiopharm Arena Ulm").
    static func namesMatch(_ lhs: String, _ rhs: String) -> Bool {
        let a = normalize(lhs)
        let b = normalize(rhs)
        guard !a.isEmpty, !b.isEmpty else { return true }
        return a.contains(b) || b.contains(a)
    }

    static func normalize(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "de_DE"))
            .replacingOccurrences(of: "ß", with: "ss")
            .filter { $0.isLetter || $0.isNumber }
    }
}

/// Data for a calendar entry ("In Kalender").
public struct CalendarEventDraft: Equatable, Sendable {
    public static let duration: TimeInterval = 2 * 60 * 60 + 15 * 60
    public static let alarmOffset: TimeInterval = -2 * 60 * 60

    public let title: String
    public let location: String?
    public let start: Date
    public let end: Date
    public let alarmOffset: TimeInterval
    public let url: URL?

    public init(game: Game, data: StaticData) {
        let home = GamePresentation.teamName(clubId: game.homeClubId, fallback: game.homeTeamName, in: data)
        let away = GamePresentation.teamName(clubId: game.awayClubId, fallback: game.awayTeamName, in: data)
        title = "\(home) – \(away)"
        switch GameVenue.resolve(game, in: data) {
        case .clubVenue(let venue):
            location = Self.address(of: venue)
        case .differentVenue(let providerName, _):
            location = providerName
        case .unknown:
            location = nil
        }
        start = game.tipOff
        end = game.tipOff.addingTimeInterval(Self.duration)
        alarmOffset = Self.alarmOffset
        url = GamePresentation.ticketLink(for: data.club(game.homeClubId))
    }

    /// "Name, Straße, PLZ Ort" with missing parts left out.
    public static func address(of venue: Venue) -> String? {
        let cityLine = [venue.postalCode, venue.city].compactMap { $0 }.joined(separator: " ")
        let parts = [venue.name, venue.street, cityLine.isEmpty ? nil : cityLine].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}

extension StaticData {
    public func club(_ id: String) -> Club? {
        clubs.first { $0.id == id }
    }
}
