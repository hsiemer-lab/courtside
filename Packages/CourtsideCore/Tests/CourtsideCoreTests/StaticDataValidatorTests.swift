import Foundation
import Testing
@testable import CourtsideCore

struct StaticDataValidatorTests {
    @Test func completeDataHasNoIssues() {
        #expect(StaticDataValidator.validate(Fixtures.data()).isEmpty)
    }

    @Test func todoEntriesMayHaveMissingValues() {
        let club = Club(id: "todo-club", name: "Todo Club", league: .proB, venueId: "venue-todo", todo: true)
        let venue = Venue(id: "venue-todo", todo: true)
        #expect(StaticDataValidator.validate(Fixtures.data(clubs: [club], venues: [venue])).isEmpty)
    }

    @Test func missingValuesWithoutTodoAreReported() {
        let club = Club(id: "c", name: "C", league: .bbl, venueId: "v")
        let venue = Venue(id: "v")
        let issues = StaticDataValidator.validate(Fixtures.data(clubs: [club], venues: [venue]))
        #expect(issues.contains { $0.subject == "Club c" && $0.message.hasPrefix("website fehlt") })
        #expect(issues.contains { $0.subject == "Halle v" && $0.message.hasPrefix("name fehlt") })
        #expect(issues.contains { $0.subject == "Halle v" && $0.message.hasPrefix("Koordinaten fehlen") })
    }

    @Test func unknownVenueIsReported() {
        let club = Club(id: "c", name: "C", league: .bbl, venueId: "nowhere", todo: true)
        let issues = StaticDataValidator.validate(Fixtures.data(clubs: [club]))
        #expect(issues.contains { $0.message.contains("Halle nowhere ist nicht definiert") })
    }

    @Test func undefinedLeagueIsReported() {
        let data = StaticData(
            season: Fixtures.season,
            leagues: [Fixtures.leagues[0]],
            clubs: [Club(id: "c", name: "C", league: .proA, venueId: "venue-test", todo: true)],
            venues: [Fixtures.completeVenue]
        )
        #expect(StaticDataValidator.validate(data).contains { $0.message.contains("Liga proA ist nicht definiert") })
    }

    @Test(arguments: [
        (52.52, 13.40, true),   // Berlin
        (47.40, 10.27, true),   // Oberstdorf
        (54.32, 10.13, true),   // Kiel
        (48.86, 2.35, false),   // Paris
        (51.25, 16.00, false),  // Poland
        (0.0, 0.0, false)
    ])
    func coordinatesMustBeInGermany(latitude: Double, longitude: Double, valid: Bool) {
        let venue = Venue(id: "v", latitude: latitude, longitude: longitude, todo: true)
        let issues = StaticDataValidator.validate(venue)
        #expect(issues.isEmpty == valid)
    }

    @Test func singleCoordinateIsReported() {
        let venue = Venue(id: "v", latitude: 51.0, todo: true)
        #expect(StaticDataValidator.validate(venue).contains { $0.message.contains("nur eine") })
    }

    @Test(arguments: ["https://example.org", "http://example.org/tickets"])
    func validURLs(string: String) throws {
        #expect(StaticDataValidator.isValidWebURL(try #require(URL(string: string))))
    }

    @Test(arguments: ["ftp://example.org", "https://localhost", "mailto:info@example.org", "example.org"])
    func invalidURLs(string: String) throws {
        #expect(!StaticDataValidator.isValidWebURL(try #require(URL(string: string))))
    }

    @Test func invalidPostalCodeAndColorAreReported() {
        let venue = Venue(id: "v", postalCode: "4174", todo: true)
        #expect(!StaticDataValidator.validate(venue).isEmpty)
        #expect(StaticDataValidator.isValidHexColor("#0B7F45"))
        #expect(!StaticDataValidator.isValidHexColor("0B7F45"))
        #expect(!StaticDataValidator.isValidHexColor("#0B7F4G"))
    }

    @Test func duplicateIDsAreReported() {
        let club = Fixtures.completeClub
        let issues = StaticDataValidator.validate(Fixtures.data(clubs: [club, club]))
        #expect(issues == [ValidationIssue(subject: "Club test-club", message: "ID ist doppelt vergeben")])
    }

    @Test func leagueSeasonMustMatchFileSeason() {
        let data = StaticData(
            season: "2025-2026", leagues: Fixtures.leagues, clubs: [Fixtures.completeClub],
            venues: [Fixtures.completeVenue]
        )
        #expect(StaticDataValidator.validate(data).count == Fixtures.leagues.count)
    }

    @Test func invalidURLInJSONFailsDecodingOrValidation() throws {
        let json = """
        {"schemaVersion": 1, "season": "2026-2027",
         "leagues": [{"id": "bbl", "name": "BBL", "shortName": "BBL", "gender": "male", "season": "2026-2027"}],
         "clubs": [{"id": "c", "name": "C", "league": "bbl", "venueId": "v", "website": "ftp://x.de", "todo": true}],
         "venues": [{"id": "v", "todo": true}]}
        """
        let data = try StaticData.decode(from: Data(json.utf8))
        #expect(StaticDataValidator.validate(data).contains { $0.message.hasPrefix("website ist keine") })
    }
}
