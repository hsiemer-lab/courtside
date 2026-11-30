import Foundation

/// Identifies a league. New leagues (e.g. 2. DBBL, BBL-Pokal) are added as new cases.
public enum LeagueID: String, Codable, CaseIterable, Sendable, Hashable {
    case bbl
    case proA
    case proB
    case dbbl1
}

public enum Gender: String, Codable, Sendable, Hashable {
    case male
    case female

    /// German UI label.
    public var label: String {
        switch self {
        case .male: "Männer"
        case .female: "Frauen"
        }
    }
}

public struct League: Identifiable, Codable, Sendable, Hashable {
    public let id: LeagueID
    public let name: String
    public let shortName: String
    public let gender: Gender
    public let season: String
    /// Name of the logo in the app's asset catalog.
    public let logoAsset: String?

    public init(id: LeagueID, name: String, shortName: String, gender: Gender, season: String, logoAsset: String? = nil) {
        self.id = id
        self.name = name
        self.shortName = shortName
        self.gender = gender
        self.season = season
        self.logoAsset = logoAsset
    }
}
