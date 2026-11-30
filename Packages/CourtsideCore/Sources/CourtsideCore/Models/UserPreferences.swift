import Foundation

public struct AreaAlertSettings: Codable, Sendable, Equatable {
    /// Off by default, must be switched on explicitly.
    public var isEnabled: Bool = false
    public var radiusKm: Int = 50
    /// Leagues for which every game within the radius triggers an alert.
    public var leagues: Set<LeagueID> = [.proA, .proB]
    /// Favorite clubs always trigger an alert, regardless of league.
    public var includeFavoritesAlways: Bool = true
    /// Hour of day for the daily hint.
    public var notifyHour: Int = 10
    /// Optionally stay quiet at the home location.
    public var quietOnHomeLocation: Bool = false

    public init() {}

    public init(from decoder: any Decoder) throws {
        let defaults = AreaAlertSettings()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? defaults.isEnabled
        radiusKm = try container.decodeIfPresent(Int.self, forKey: .radiusKm) ?? defaults.radiusKm
        leagues = try container.decodeLeagueSet(forKey: .leagues) ?? defaults.leagues
        includeFavoritesAlways = try container.decodeIfPresent(Bool.self, forKey: .includeFavoritesAlways)
            ?? defaults.includeFavoritesAlways
        notifyHour = try container.decodeIfPresent(Int.self, forKey: .notifyHour) ?? defaults.notifyHour
        quietOnHomeLocation = try container.decodeIfPresent(Bool.self, forKey: .quietOnHomeLocation)
            ?? defaults.quietOnHomeLocation
    }
}

public struct UserPreferences: Codable, Sendable, Equatable {
    public var selectedLeagues: Set<LeagueID> = []
    public var favoriteClubIds: Set<String> = []
    public var nearbyRadiusKm: Int = 75
    public var notifyOnTipOff: Bool = false
    public var notifyOnFinal: Bool = false
    public var areaAlert: AreaAlertSettings = AreaAlertSettings()

    public init() {}

    public init(selectedLeagues: Set<LeagueID>, favoriteClubIds: Set<String>) {
        self.selectedLeagues = selectedLeagues
        self.favoriteClubIds = favoriteClubIds
    }

    /// Missing keys fall back to defaults and unknown league IDs are dropped, so data stored by
    /// an older or newer app version can still be read.
    public init(from decoder: any Decoder) throws {
        let defaults = UserPreferences()
        let container = try decoder.container(keyedBy: CodingKeys.self)
        selectedLeagues = try container.decodeLeagueSet(forKey: .selectedLeagues) ?? defaults.selectedLeagues
        favoriteClubIds = try container.decodeIfPresent(Set<String>.self, forKey: .favoriteClubIds)
            ?? defaults.favoriteClubIds
        nearbyRadiusKm = try container.decodeIfPresent(Int.self, forKey: .nearbyRadiusKm) ?? defaults.nearbyRadiusKm
        notifyOnTipOff = try container.decodeIfPresent(Bool.self, forKey: .notifyOnTipOff) ?? defaults.notifyOnTipOff
        notifyOnFinal = try container.decodeIfPresent(Bool.self, forKey: .notifyOnFinal) ?? defaults.notifyOnFinal
        areaAlert = try container.decodeIfPresent(AreaAlertSettings.self, forKey: .areaAlert) ?? defaults.areaAlert
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    public static func decoded(from data: Data) throws -> UserPreferences {
        try JSONDecoder().decode(UserPreferences.self, from: data)
    }
}

extension KeyedDecodingContainer {
    /// Decodes a set of league IDs, ignoring raw values this app version does not know.
    func decodeLeagueSet(forKey key: Key) throws -> Set<LeagueID>? {
        guard let raw = try decodeIfPresent([String].self, forKey: key) else { return nil }
        return Set(raw.compactMap(LeagueID.init(rawValue:)))
    }
}
