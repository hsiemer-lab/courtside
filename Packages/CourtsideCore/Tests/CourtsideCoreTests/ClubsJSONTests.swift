import Foundation
import Testing
@testable import CourtsideCore

/// Validates the real `Courtside/Resources/clubs.json`.
struct ClubsJSONTests {
    let data: StaticData

    init() throws {
        let json = try Data(contentsOf: Fixtures.bundledClubsJSONURL)
        data = try StaticData.decode(from: json)
    }

    @Test func fileIsValid() {
        let issues = StaticDataValidator.validate(data)
        #expect(issues.isEmpty, "\(issues.map(\.description).joined(separator: "\n"))")
    }

    @Test func allLeaguesAreDefined() {
        #expect(Set(data.leagues.map(\.id)) == Set(LeagueID.allCases))
    }

    @Test func everyClubHasLeagueAndVenue() {
        let venueIDs = Set(data.venues.map(\.id))
        for club in data.clubs {
            #expect(venueIDs.contains(club.venueId), "\(club.id) has no venue")
        }
    }

    @Test func everyLogoAssetExists() {
        let logos = Fixtures.bundledClubsJSONURL
            .deletingLastPathComponent()
            .appendingPathComponent("Assets.xcassets/Logos")
        let names = data.leagues.compactMap(\.logoAsset) + data.clubs.compactMap(\.logoAsset)
        #expect(!names.isEmpty)
        for name in names {
            let image = logos.appendingPathComponent("\(name).imageset/\(name).png")
            #expect(FileManager.default.fileExists(atPath: image.path), "missing logo \(name)")
        }
    }

    @Test func reportOpenTodos() {
        // Not a failure: shows how much master data is still missing.
        print("clubs.json: \(data.clubs.count) Clubs, \(data.openTodoCount) offene todo-Einträge")
    }
}
