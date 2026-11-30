import Foundation

/// Read access to the curated master data (leagues, clubs, venues).
public protocol StaticDataStore: Sendable {
    var leagues: [League] { get }
    var clubs: [Club] { get }
    var venues: [Venue] { get }
}

/// Master data decoded from `clubs.json`.
public struct StaticData: StaticDataStore, Codable, Sendable, Equatable {
    public let schemaVersion: Int
    public let season: String
    public let leagues: [League]
    public let clubs: [Club]
    public let venues: [Venue]

    public init(schemaVersion: Int = 1, season: String, leagues: [League], clubs: [Club], venues: [Venue]) {
        self.schemaVersion = schemaVersion
        self.season = season
        self.leagues = leagues
        self.clubs = clubs
        self.venues = venues
    }

    public static func decode(from data: Data) throws -> StaticData {
        try JSONDecoder().decode(StaticData.self, from: data)
    }

    public func league(_ id: LeagueID) -> League? {
        leagues.first { $0.id == id }
    }

    public func venue(for club: Club) -> Venue? {
        venues.first { $0.id == club.venueId }
    }

    public func clubs(in league: LeagueID) -> [Club] {
        clubs.filter { $0.league == league }
    }

    /// Leagues in the canonical order of `LeagueID.allCases`.
    public var orderedLeagues: [League] {
        LeagueID.allCases.compactMap { league($0) }
    }

    /// Number of clubs and venues still marked as `todo`.
    public var openTodoCount: Int {
        clubs.filter(\.todo).count + venues.filter(\.todo).count
    }
}
