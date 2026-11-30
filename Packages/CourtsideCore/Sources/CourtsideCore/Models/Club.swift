import Foundation

/// A club in one league. Optional fields stay `nil` until they are verified (`todo == true`).
public struct Club: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    public let name: String
    public let shortName: String?
    public let league: LeagueID
    public let venueId: String
    public let website: URL?
    public let ticketURL: URL?
    public let newsFeedURL: URL?
    public let logoAsset: String?
    public let primaryColorHex: String?
    /// Team IDs per data provider, e.g. `["apiBasketball": 533, "theSportsDB": 135430]`.
    public let providerIds: [String: Int]
    public let todo: Bool

    public init(
        id: String,
        name: String,
        shortName: String? = nil,
        league: LeagueID,
        venueId: String,
        website: URL? = nil,
        ticketURL: URL? = nil,
        newsFeedURL: URL? = nil,
        logoAsset: String? = nil,
        primaryColorHex: String? = nil,
        providerIds: [String: Int] = [:],
        todo: Bool = false
    ) {
        self.id = id
        self.name = name
        self.shortName = shortName
        self.league = league
        self.venueId = venueId
        self.website = website
        self.ticketURL = ticketURL
        self.newsFeedURL = newsFeedURL
        self.logoAsset = logoAsset
        self.primaryColorHex = primaryColorHex
        self.providerIds = providerIds
        self.todo = todo
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        shortName = try container.decodeIfPresent(String.self, forKey: .shortName)
        league = try container.decode(LeagueID.self, forKey: .league)
        venueId = try container.decode(String.self, forKey: .venueId)
        website = try container.decodeIfPresent(URL.self, forKey: .website)
        ticketURL = try container.decodeIfPresent(URL.self, forKey: .ticketURL)
        newsFeedURL = try container.decodeIfPresent(URL.self, forKey: .newsFeedURL)
        logoAsset = try container.decodeIfPresent(String.self, forKey: .logoAsset)
        primaryColorHex = try container.decodeIfPresent(String.self, forKey: .primaryColorHex)
        providerIds = try container.decodeIfPresent([String: Int].self, forKey: .providerIds) ?? [:]
        todo = try container.decodeIfPresent(Bool.self, forKey: .todo) ?? false
    }

    /// Short name for compact UI, falling back to the full name.
    public var displayShortName: String { shortName ?? name }
}
