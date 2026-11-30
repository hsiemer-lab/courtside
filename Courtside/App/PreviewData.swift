#if DEBUG
import Foundation
import CourtsideCore

/// Fictional mock data for SwiftUI previews only. Never shipped as real master data.
enum PreviewData {
    static let season = "2026-2027"

    static let staticData = StaticData(
        season: season,
        leagues: [
            League(id: .bbl, name: "easyCredit BBL", shortName: "BBL", gender: .male, season: season),
            League(id: .proA, name: "BARMER 2. Basketball Bundesliga ProA", shortName: "ProA", gender: .male, season: season),
            League(id: .proB, name: "BARMER 2. Basketball Bundesliga ProB", shortName: "ProB", gender: .male, season: season),
            League(id: .dbbl1, name: "Toyota 1. DBBL", shortName: "DBBL", gender: .female, season: season)
        ],
        clubs: [
            Club(id: "preview-a", name: "Beispielstadt Baskets", league: .bbl, venueId: "preview-venue-a", todo: true),
            Club(id: "preview-b", name: "Musterhausen Riders", league: .bbl, venueId: "preview-venue-b", todo: true),
            Club(id: "preview-c", name: "Testdorf Towers", league: .proA, venueId: "preview-venue-b", todo: true),
            Club(id: "preview-d", name: "Probeburg Stars", league: .dbbl1, venueId: "preview-venue-a", todo: true)
        ],
        venues: [
            Venue(id: "preview-venue-a", name: "Beispielarena", city: "Beispielstadt", todo: true),
            Venue(id: "preview-venue-b", todo: true)
        ]
    )

    static var preferences: UserPreferences {
        UserPreferences(selectedLeagues: [.bbl, .proA], favoriteClubIds: ["preview-a", "preview-c"])
    }
}
#endif
