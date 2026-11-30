import Foundation

public struct GeoPoint: Codable, Sendable, Hashable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    /// Great-circle distance ("Luftlinie") in kilometres.
    public func distanceKm(to other: GeoPoint) -> Double {
        let radius = 6371.0088
        let lat1 = latitude * .pi / 180
        let lat2 = other.latitude * .pi / 180
        let dLat = (other.latitude - latitude) * .pi / 180
        let dLon = (other.longitude - longitude) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * atan2(sqrt(a), sqrt(1 - a))
    }
}

extension Venue {
    public var geoPoint: GeoPoint? {
        guard let latitude, let longitude else { return nil }
        return GeoPoint(latitude: latitude, longitude: longitude)
    }
}

/// Time window of the "In der Nähe" filter. Days are Berlin days.
public enum NearbyPeriod: Hashable, Sendable {
    case today
    /// Friday to Sunday of the current week (from today if the weekend has started).
    case weekend
    case sevenDays
    case custom(start: Date, end: Date)

    public var label: String {
        switch self {
        case .today: "Heute"
        case .weekend: "Dieses Wochenende"
        case .sevenDays: "7 Tage"
        case .custom(let start, let end): "\(BerlinTime.shortDay(start)) – \(BerlinTime.shortDay(end))"
        }
    }

    public func interval(now: Date) -> DateInterval {
        let calendar = BerlinTime.calendar
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int, from date: Date = today) -> Date {
            calendar.date(byAdding: .day, value: offset, to: date) ?? date
        }
        switch self {
        case .today:
            return DateInterval(start: today, end: day(1))
        case .sevenDays:
            return DateInterval(start: today, end: day(7))
        case .weekend:
            // weekday: 1 = Sunday … 7 = Saturday
            let weekday = calendar.component(.weekday, from: today)
            let daysUntilMonday = weekday == 1 ? 1 : 9 - weekday
            let monday = day(daysUntilMonday)
            let friday = day(-3, from: monday)
            return DateInterval(start: max(friday, today), end: monday)
        case .custom(let start, let end):
            let first = calendar.startOfDay(for: min(start, end))
            let last = calendar.startOfDay(for: max(start, end))
            return DateInterval(start: first, end: day(1, from: last))
        }
    }
}

public struct NearbyFilter: Hashable, Sendable {
    public static let radiusOptions = [25, 50, 75, 100, 150]

    public var center: GeoPoint
    public var radiusKm: Int
    public var period: NearbyPeriod
    public var leagues: Set<LeagueID>

    public init(center: GeoPoint, radiusKm: Int = 75, period: NearbyPeriod = .sevenDays, leagues: Set<LeagueID> = Set(LeagueID.allCases)) {
        self.center = center
        self.radiusKm = radiusKm
        self.period = period
        self.leagues = leagues
    }
}

public struct NearbyGame: Identifiable, Sendable, Equatable {
    public let game: Game
    public let venue: Venue
    public let distanceKm: Double
    public let isFavorite: Bool
    /// The provider names a different arena; the distance refers to the home club's arena.
    public let venueDiffers: Bool

    public var id: String { game.id }
}

/// All games at one arena, for a map pin.
public struct VenuePin: Identifiable, Sendable, Equatable {
    public let venue: Venue
    public let coordinate: GeoPoint
    public let distanceKm: Double
    public let games: [NearbyGame]

    public var id: String { venue.id }
    public var nextGame: NearbyGame? { games.first }
}

public enum NearbyFinder {
    /// Games of all clubs (not only favorites) whose arena lies within the radius, sorted by
    /// tip-off and distance. Finished and cancelled games are left out.
    public static func games(
        _ games: [Game],
        data: StaticData,
        filter: NearbyFilter,
        favoriteClubIds: Set<String>,
        now: Date
    ) -> [NearbyGame] {
        let interval = filter.period.interval(now: now)
        let venues = Dictionary(data.venues.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let result: [NearbyGame] = games.compactMap { game in
            guard filter.leagues.contains(game.league),
                  !game.status.isOver,
                  interval.contains(game.tipOff) || game.status.isLive,
                  let venueId = game.venueId,
                  let venue = venues[venueId],
                  let point = venue.geoPoint
            else { return nil }
            let distance = filter.center.distanceKm(to: point)
            guard distance <= Double(filter.radiusKm) else { return nil }
            let differs: Bool
            if case .differentVenue = GameVenue.resolve(game, in: data) { differs = true } else { differs = false }
            return NearbyGame(
                game: game, venue: venue, distanceKm: distance,
                isFavorite: game.involvesAny(of: favoriteClubIds), venueDiffers: differs
            )
        }
        return result.sorted {
            $0.game.tipOff == $1.game.tipOff ? $0.distanceKm < $1.distanceKm : $0.game.tipOff < $1.game.tipOff
        }
    }

    public static func pins(_ games: [NearbyGame]) -> [VenuePin] {
        let grouped = Dictionary(grouping: games, by: \.venue.id)
        return grouped.values.compactMap { group in
            guard let first = group.first, let point = first.venue.geoPoint else { return nil }
            return VenuePin(venue: first.venue, coordinate: point, distanceKm: first.distanceKm, games: group.sorted { $0.game.tipOff < $1.game.tipOff })
        }
        .sorted { $0.distanceKm < $1.distanceKm }
    }

    /// e.g. "23 km", "< 1 km"
    public static func distanceText(_ km: Double) -> String {
        km < 1 ? "< 1 km" : "\(Int(km.rounded())) km"
    }
}
