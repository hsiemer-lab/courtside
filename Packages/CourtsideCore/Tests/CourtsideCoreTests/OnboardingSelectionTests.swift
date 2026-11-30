import Foundation
import Testing
@testable import CourtsideCore

struct OnboardingSelectionTests {
    let venues = [
        Venue(id: "v-giessen", city: "Gießen", todo: true),
        Venue(id: "v-other", todo: true)
    ]
    let clubs = [
        Club(id: "ulm", name: "Ulm", league: .bbl, venueId: "v-other", todo: true),
        Club(id: "alba", name: "ALBA Berlin", league: .bbl, venueId: "v-other", todo: true),
        Club(id: "wuerzburg", name: "s.Oliver Würzburg", league: .bbl, venueId: "v-other", todo: true),
        Club(id: "giessen", name: "46ers", league: .proA, venueId: "v-giessen", todo: true),
        Club(id: "keltern", name: "Stars Keltern", league: .dbbl1, venueId: "v-other", todo: true)
    ]

    var data: StaticData {
        StaticData(season: Fixtures.season, leagues: Fixtures.leagues, clubs: clubs, venues: venues)
    }

    @Test func needsAtLeastOneLeague() {
        var selection = OnboardingSelection()
        #expect(!selection.canContinueFromLeagues)
        selection.toggleLeague(.proA, clubs: clubs)
        #expect(selection.canContinueFromLeagues)
    }

    @Test func deselectingLeagueRemovesItsFavorites() {
        var selection = OnboardingSelection(selectedLeagues: [.bbl, .proA], favoriteClubIds: ["ulm", "giessen"])
        selection.toggleLeague(.bbl, clubs: clubs)
        #expect(selection.selectedLeagues == [.proA])
        #expect(selection.favoriteClubIds == ["giessen"])
    }

    @Test func toggleClub() {
        var selection = OnboardingSelection(selectedLeagues: [.bbl])
        selection.toggleClub("ulm")
        #expect(selection.isFavorite("ulm"))
        selection.toggleClub("ulm")
        #expect(!selection.isFavorite("ulm"))
    }

    @Test func selectAndDeselectAll() {
        var selection = OnboardingSelection(selectedLeagues: [.bbl, .proA], favoriteClubIds: ["giessen"])
        let bbl = data.clubs(in: .bbl)
        selection.selectAll(bbl)
        #expect(selection.allSelected(bbl))
        #expect(selection.favoriteClubIds == ["ulm", "alba", "wuerzburg", "giessen"])
        selection.deselectAll(bbl)
        #expect(selection.favoriteClubIds == ["giessen"])
        #expect(!selection.allSelected([]))
    }

    @Test func sectionsFollowLeagueOrderAndSortByName() {
        let selection = OnboardingSelection(selectedLeagues: [.dbbl1, .bbl, .proB])
        let sections = selection.sections(in: data, searchText: "")
        #expect(sections.map(\.id) == [.bbl, .proB, .dbbl1])
        #expect(sections[0].clubs.map(\.id) == ["alba", "wuerzburg", "ulm"])
        // ProB has no clubs yet but stays visible so the UI can say so.
        #expect(sections[1].clubs.isEmpty)
    }

    @Test func searchIgnoresCaseAndDiacriticsAndMatchesCity() {
        let selection = OnboardingSelection(selectedLeagues: [.bbl, .proA, .proB])
        #expect(selection.sections(in: data, searchText: "wurzburg").flatMap(\.clubs).map(\.id) == ["wuerzburg"])
        #expect(selection.sections(in: data, searchText: "GIESSEN").flatMap(\.clubs).map(\.id) == ["giessen"])
        #expect(selection.sections(in: data, searchText: "gießen").flatMap(\.clubs).map(\.id) == ["giessen"])
        #expect(selection.sections(in: data, searchText: "  alba ").map(\.id) == [.bbl])
    }

    @Test func appliedDropsFavoritesOutsideSelectedLeagues() {
        let selection = OnboardingSelection(selectedLeagues: [.proA], favoriteClubIds: ["giessen", "ulm", "unknown"])
        var preferences = UserPreferences()
        preferences.nearbyRadiusKm = 100
        let result = selection.applied(to: preferences, clubs: clubs)
        #expect(result.selectedLeagues == [.proA])
        #expect(result.favoriteClubIds == ["giessen"])
        #expect(result.nearbyRadiusKm == 100)
    }
}
