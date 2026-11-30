import Foundation
import Testing
@testable import CourtsideCore

struct RoutedProviderTests {
    let clubs = [
        Club(id: "b1", name: "B1", league: .bbl, venueId: "v", todo: true),
        Club(id: "b2", name: "B2", league: .bbl, venueId: "v", todo: true),
        Club(id: "p1", name: "P1", league: .proB, venueId: "v", todo: true),
        Club(id: "p2", name: "P2", league: .proB, venueId: "v", todo: true)
    ]

    @Test func routesPerLeague() async throws {
        let mock = MockGameDataProvider(clubs: clubs, referenceDate: GameFactory.now, now: { GameFactory.now })
        let empty = MockGameDataProvider(clubs: [], referenceDate: GameFactory.now)
        let router = RoutedGameDataProvider([
            .init(provider: mock, leagues: [.bbl]),
            .init(provider: empty, leagues: [.bbl, .proB])  // bbl already taken by the first route
        ])
        #expect(try await router.schedule(league: .bbl, season: "s").isEmpty == false)
        #expect(try await router.schedule(league: .proB, season: "s").isEmpty)
        #expect(try await router.schedule(league: .dbbl1, season: "s").isEmpty)
        let today = try await router.games(on: GameFactory.now, leagues: [.bbl, .proB])
        #expect(today.allSatisfy { $0.league == .bbl })
        #expect(try await router.liveGames(leagues: [.bbl]).count == 1)
        let id = try #require(today.first?.id)
        #expect(try await router.game(id: id).id == id)
        await #expect(throws: GameDataError.notFound) { _ = try await router.game(id: "nope") }
    }
}

struct DirectionsTests {
    @Test func usesCoordinatesThenAddress() throws {
        let withCoords = Venue(id: "v", name: "Halle", latitude: 51.25, longitude: 6.39)
        let url = try #require(GamePresentation.directionsURL(to: withCoords))
        #expect(url.absoluteString == "https://maps.apple.com/?daddr=51.25,6.39&q=Halle")

        let withAddress = Venue(id: "v", name: "Halle", street: "Weg 1", postalCode: "41747", city: "Viersen", todo: true)
        let addressURL = try #require(GamePresentation.directionsURL(to: withAddress))
        #expect(addressURL.query?.contains("daddr=Halle,%20Weg%201,%2041747%20Viersen") == true)

        #expect(GamePresentation.directionsURL(to: Venue(id: "v", name: "Halle", city: "Viersen", todo: true)) == nil)
    }

    @Test func shareText() {
        let data = StaticData(season: "s", leagues: Fixtures.leagues, clubs: [], venues: [])
        let upcoming = GameFactory.game("a", home: "x", away: "y", tipOff: GameFactory.now)
        #expect(GamePresentation.shareText(upcoming, data: data) == "X – Y, Samstag, 28. November 2026, 12:00 Uhr")
        let finished = GameFactory.game("a", home: "x", away: "y", tipOff: GameFactory.now, status: .finished)
        #expect(GamePresentation.shareText(finished, data: data) == "X – Y 80:70 (Endstand)")
    }
}
