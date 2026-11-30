import Foundation
import Testing
@testable import CourtsideCore

struct UserPreferencesTests {
    @Test func defaultsMatchPlan() {
        let preferences = UserPreferences()
        #expect(preferences.nearbyRadiusKm == 75)
        #expect(preferences.areaAlert.isEnabled == false)
        #expect(preferences.areaAlert.radiusKm == 50)
        #expect(preferences.areaAlert.leagues == [.proA, .proB])
        #expect(preferences.areaAlert.includeFavoritesAlways)
        #expect(preferences.areaAlert.notifyHour == 10)
    }

    @Test func roundTrip() throws {
        var preferences = UserPreferences(selectedLeagues: [.bbl, .dbbl1], favoriteClubIds: ["a", "b"])
        preferences.notifyOnFinal = true
        preferences.areaAlert.isEnabled = true
        preferences.areaAlert.leagues = [.bbl]
        let decoded = try UserPreferences.decoded(from: preferences.encoded())
        #expect(decoded == preferences)
    }

    @Test func missingKeysFallBackToDefaults() throws {
        let json = #"{"selectedLeagues": ["proA"]}"#
        let decoded = try UserPreferences.decoded(from: Data(json.utf8))
        var expected = UserPreferences()
        expected.selectedLeagues = [.proA]
        #expect(decoded == expected)
    }

    @Test func unknownLeaguesAreIgnored() throws {
        let json = #"{"selectedLeagues": ["bbl", "dbbl2"], "areaAlert": {"leagues": ["cup"], "radiusKm": 25}}"#
        let decoded = try UserPreferences.decoded(from: Data(json.utf8))
        #expect(decoded.selectedLeagues == [.bbl])
        #expect(decoded.areaAlert.leagues.isEmpty)
        #expect(decoded.areaAlert.radiusKm == 25)
    }
}
