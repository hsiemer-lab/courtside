import Foundation

/// An arena. Every field except `id` may be missing while the master data is still being
/// filled in (`todo == true`). Missing values are hidden in the UI, never invented.
public struct Venue: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let name: String?
    public let street: String?
    public let postalCode: String?
    public let city: String?
    public let latitude: Double?
    public let longitude: Double?
    public let todo: Bool

    public init(
        id: String,
        name: String? = nil,
        street: String? = nil,
        postalCode: String? = nil,
        city: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        todo: Bool = false
    ) {
        self.id = id
        self.name = name
        self.street = street
        self.postalCode = postalCode
        self.city = city
        self.latitude = latitude
        self.longitude = longitude
        self.todo = todo
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decodeIfPresent(String.self, forKey: .name)
        street = try container.decodeIfPresent(String.self, forKey: .street)
        postalCode = try container.decodeIfPresent(String.self, forKey: .postalCode)
        city = try container.decodeIfPresent(String.self, forKey: .city)
        latitude = try container.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try container.decodeIfPresent(Double.self, forKey: .longitude)
        todo = try container.decodeIfPresent(Bool.self, forKey: .todo) ?? false
    }

    /// True if both coordinates are known.
    public var hasCoordinates: Bool { latitude != nil && longitude != nil }
}
