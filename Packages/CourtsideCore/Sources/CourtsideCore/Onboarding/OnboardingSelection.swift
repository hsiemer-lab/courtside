import Foundation

/// Clubs of one league, as shown in the club selection step.
public struct ClubSection: Identifiable, Sendable, Equatable {
    public let league: League
    public let clubs: [Club]

    public var id: LeagueID { league.id }

    public init(league: League, clubs: [Club]) {
        self.league = league
        self.clubs = clubs
    }
}

/// Selection state of the onboarding flow (leagues and favorite clubs).
public struct OnboardingSelection: Sendable, Equatable {
    public private(set) var selectedLeagues: Set<LeagueID>
    public private(set) var favoriteClubIds: Set<String>

    public init(selectedLeagues: Set<LeagueID> = [], favoriteClubIds: Set<String> = []) {
        self.selectedLeagues = selectedLeagues
        self.favoriteClubIds = favoriteClubIds
    }

    public init(preferences: UserPreferences) {
        self.init(selectedLeagues: preferences.selectedLeagues, favoriteClubIds: preferences.favoriteClubIds)
    }

    /// At least one league is required to continue to the club step.
    public var canContinueFromLeagues: Bool { !selectedLeagues.isEmpty }

    public func isSelected(_ league: LeagueID) -> Bool { selectedLeagues.contains(league) }
    public func isFavorite(_ clubId: String) -> Bool { favoriteClubIds.contains(clubId) }

    /// Toggles a league. Deselecting a league also removes its clubs from the favorites.
    public mutating func toggleLeague(_ league: LeagueID, clubs: [Club]) {
        if selectedLeagues.remove(league) != nil {
            let removed = Set(clubs.filter { $0.league == league }.map(\.id))
            favoriteClubIds.subtract(removed)
        } else {
            selectedLeagues.insert(league)
        }
    }

    public mutating func toggleClub(_ clubId: String) {
        if favoriteClubIds.remove(clubId) == nil {
            favoriteClubIds.insert(clubId)
        }
    }

    public mutating func selectAll(_ clubs: [Club]) {
        favoriteClubIds.formUnion(clubs.map(\.id))
    }

    public mutating func deselectAll(_ clubs: [Club]) {
        favoriteClubIds.subtract(clubs.map(\.id))
    }

    public func allSelected(_ clubs: [Club]) -> Bool {
        !clubs.isEmpty && clubs.allSatisfy { favoriteClubIds.contains($0.id) }
    }

    /// Writes the selection into the preferences. Favorites of clubs outside the selected
    /// leagues or unknown to the master data are dropped.
    public func applied(to preferences: UserPreferences, clubs: [Club]) -> UserPreferences {
        var result = preferences
        result.selectedLeagues = selectedLeagues
        let allowed = Set(clubs.filter { selectedLeagues.contains($0.league) }.map(\.id))
        result.favoriteClubIds = favoriteClubIds.intersection(allowed)
        return result
    }

    /// Clubs of the selected leagues grouped by league, sorted by name and filtered by a
    /// case- and diacritic-insensitive search on club name, short name and venue city.
    /// Leagues without matching clubs are kept while the search is empty, so the UI can
    /// show that no clubs are stored yet.
    public func sections(in data: StaticData, searchText: String) -> [ClubSection] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return data.orderedLeagues
            .filter { selectedLeagues.contains($0.id) }
            .compactMap { league in
                let clubs = data.clubs(in: league.id)
                    .filter { query.isEmpty || Self.matches($0, query: query, city: data.venue(for: $0)?.city) }
                    .sorted { $0.name.compare($1.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedAscending }
                if clubs.isEmpty && !query.isEmpty { return nil }
                return ClubSection(league: league, clubs: clubs)
            }
    }

    static func matches(_ club: Club, query: String, city: String?) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        let foldedQuery = fold(query)
        return [club.name, club.shortName, city]
            .compactMap { $0 }
            .contains { fold($0).range(of: foldedQuery, options: options) != nil }
    }

    /// Treats "ß" like "ss" so "Giessen" finds "Gießen".
    static func fold(_ text: String) -> String {
        text.replacingOccurrences(of: "ß", with: "ss").replacingOccurrences(of: "ẞ", with: "SS")
    }
}
