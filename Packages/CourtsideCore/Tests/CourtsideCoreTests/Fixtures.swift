import Foundation
@testable import CourtsideCore

enum Fixtures {
    static let season = "2026-2027"

    static let leagues: [League] = [
        League(id: .bbl, name: "easyCredit BBL", shortName: "BBL", gender: .male, season: season),
        League(id: .proA, name: "ProA", shortName: "ProA", gender: .male, season: season),
        League(id: .proB, name: "ProB", shortName: "ProB", gender: .male, season: season),
        League(id: .dbbl1, name: "Toyota 1. DBBL", shortName: "DBBL", gender: .female, season: season)
    ]

    static let completeVenue = Venue(
        id: "venue-test", name: "Testhalle", street: "Teststraße 1", postalCode: "41747",
        city: "Viersen", latitude: 51.25, longitude: 6.39
    )

    static let completeClub = Club(
        id: "test-club", name: "Test Club", league: .bbl, venueId: "venue-test",
        website: URL(string: "https://example.org")
    )

    static func data(clubs: [Club] = [completeClub], venues: [Venue] = [completeVenue]) -> StaticData {
        StaticData(season: season, leagues: leagues, clubs: clubs, venues: venues)
    }

    /// The real master data file shipped with the app.
    static var bundledClubsJSONURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // CourtsideCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // CourtsideCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("Courtside/Resources/clubs.json")
    }
}
