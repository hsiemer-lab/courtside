import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A place to play or watch basketball: an outdoor court, a hall, or a curated centre.
public struct BasketballPlace: Identifiable, Codable, Sendable, Hashable {
    public enum Kind: String, Codable, Sendable {
        /// Outdoor court (OpenStreetMap `leisure=pitch`).
        case court
        /// Sports hall with basketball.
        case hall
        /// Curated basketball centre with booking (e.g. OrangeDNA).
        case center

        public var label: String {
            switch self {
            case .court: "Freiplatz"
            case .hall: "Halle"
            case .center: "Basketball-Center"
            }
        }
    }

    public let id: String
    public let name: String?
    public let kind: Kind
    public let coordinate: GeoPoint
    public let address: String?
    public let website: URL?
    public let bookingURL: URL?
    public let openingHours: String?
    public let notes: String?
    public let hoops: Int?
    public let isLit: Bool?
    public let surface: String?
    /// "OpenStreetMap" or "Courtside" (curated).
    public let source: String

    public init(
        id: String, name: String?, kind: Kind, coordinate: GeoPoint, address: String? = nil,
        website: URL? = nil, bookingURL: URL? = nil, openingHours: String? = nil, notes: String? = nil,
        hoops: Int? = nil, isLit: Bool? = nil, surface: String? = nil, source: String
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.coordinate = coordinate
        self.address = address
        self.website = website
        self.bookingURL = bookingURL
        self.openingHours = openingHours
        self.notes = notes
        self.hoops = hoops
        self.isLit = isLit
        self.surface = surface
        self.source = source
    }

    public var displayName: String { name ?? kind.label }
}

public struct NearbyPlace: Identifiable, Sendable, Equatable {
    public let place: BasketballPlace
    public let distanceKm: Double
    public var id: String { place.id }

    public init(place: BasketballPlace, distanceKm: Double) {
        self.place = place
        self.distanceKm = distanceKm
    }
}

public protocol PlacesProvider: Sendable {
    func places(around center: GeoPoint, radiusKm: Double) async throws -> [BasketballPlace]
}

public enum PlaceFinder {
    /// Basketball places are searched in a smaller radius than games, so the map stays usable.
    public static let maxRadiusKm = 10.0

    /// Curated places within the radius plus OpenStreetMap places, without OSM entries that
    /// duplicate a curated place (closer than 150 m), sorted by distance.
    public static func combine(curated: [BasketballPlace], osm: [BasketballPlace], center: GeoPoint, radiusKm: Double) -> [NearbyPlace] {
        let curatedInRange = curated.filter { center.distanceKm(to: $0.coordinate) <= radiusKm }
        let osmFiltered = osm.filter { candidate in
            !curatedInRange.contains { $0.coordinate.distanceKm(to: candidate.coordinate) < 0.15 }
        }
        return (curatedInRange + osmFiltered)
            .map { NearbyPlace(place: $0, distanceKm: center.distanceKm(to: $0.coordinate)) }
            .filter { $0.distanceKm <= radiusKm }
            .sorted { $0.distanceKm < $1.distanceKm }
    }
}

/// Basketball courts and halls from OpenStreetMap via the Overpass API.
/// Data © OpenStreetMap contributors, ODbL.
public struct OverpassPlacesProvider: PlacesProvider {
    public static let endpoint = URL(string: "https://overpass-api.de/api/interpreter")
    private let http: any HTTPClient

    public init(http: any HTTPClient = URLSessionHTTPClient()) {
        self.http = http
    }

    public func places(around center: GeoPoint, radiusKm: Double) async throws -> [BasketballPlace] {
        guard let endpoint = Self.endpoint,
              var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)
        else { throw GameDataError.network("invalid URL") }
        components.queryItems = [URLQueryItem(name: "data", value: OverpassQuery.basketball(around: center, radiusMeters: Int(radiusKm * 1000)))]
        guard let url = components.url else { throw GameDataError.network("invalid URL") }
        let (data, status): (Data, Int)
        do {
            (data, status) = try await http.get(url, headers: ["User-Agent": "Courtside/0.1 (private iOS app)"])
        } catch {
            throw GameDataError.network(String(describing: error))
        }
        guard (200..<300).contains(status) else { throw GameDataError.http(status: status) }
        do {
            return try OverpassParser.parse(data)
        } catch {
            throw GameDataError.decoding(String(describing: error))
        }
    }
}

public enum OverpassQuery {
    public static func basketball(around center: GeoPoint, radiusMeters: Int) -> String {
        let around = "(around:\(radiusMeters),\(center.latitude),\(center.longitude))"
        let sport = "[\"sport\"~\"(^|;)basketball(;|$)\"]"
        return """
        [out:json][timeout:25];
        (
          nwr["leisure"="pitch"]\(sport)\(around);
          nwr["leisure"~"^(sports_centre|sports_hall)$"]\(sport)\(around);
          nwr["building"="sports_hall"]\(sport)\(around);
        );
        out center tags 300;
        """
    }
}

public enum OverpassParser {
    struct Response: Decodable {
        let elements: [Element]
    }

    struct Element: Decodable {
        struct Center: Decodable {
            let lat: Double
            let lon: Double
        }

        let type: String
        let id: Int64
        let lat: Double?
        let lon: Double?
        let center: Center?
        let tags: [String: String]?
    }

    public static func parse(_ data: Data) throws -> [BasketballPlace] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        var seen: Set<String> = []
        return response.elements.compactMap { element in
            let tags = element.tags ?? [:]
            if let access = tags["access"], ["private", "no"].contains(access) { return nil }
            guard let latitude = element.lat ?? element.center?.lat,
                  let longitude = element.lon ?? element.center?.lon
            else { return nil }
            let id = "osm-\(element.type)-\(element.id)"
            guard seen.insert(id).inserted else { return nil }

            let isPitch = tags["leisure"] == "pitch"
            let indoor = tags["indoor"] == "yes" || tags["covered"] == "yes"
            let kind: BasketballPlace.Kind = isPitch && !indoor ? .court : .hall
            return BasketballPlace(
                id: id,
                name: tags["name"],
                kind: kind,
                coordinate: GeoPoint(latitude: latitude, longitude: longitude),
                address: address(tags),
                website: (tags["website"] ?? tags["contact:website"]).flatMap { URL(string: $0) },
                openingHours: tags["opening_hours"],
                hoops: tags["hoops"].flatMap { Int($0) },
                isLit: tags["lit"].map { $0 == "yes" },
                surface: tags["surface"].map(surfaceLabel),
                source: "OpenStreetMap"
            )
        }
    }

    static func address(_ tags: [String: String]) -> String? {
        let street = [tags["addr:street"], tags["addr:housenumber"]].compactMap { $0 }.joined(separator: " ")
        let city = [tags["addr:postcode"], tags["addr:city"]].compactMap { $0 }.joined(separator: " ")
        let parts = [street, city].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    static func surfaceLabel(_ value: String) -> String {
        switch value {
        case "asphalt": "Asphalt"
        case "concrete": "Beton"
        case "tartan": "Tartan"
        case "artificial_turf": "Kunstrasen"
        case "acrylic": "Acryl"
        case "rubber": "Gummi"
        case "wood": "Holz"
        case "paving_stones": "Pflaster"
        default: value
        }
    }
}

/// Curated places from `places.json`.
public struct CuratedPlacesFile: Codable, Sendable {
    public let places: [BasketballPlace]

    public static func decode(from data: Data) throws -> [BasketballPlace] {
        try JSONDecoder().decode(CuratedPlacesFile.self, from: data).places
    }
}
