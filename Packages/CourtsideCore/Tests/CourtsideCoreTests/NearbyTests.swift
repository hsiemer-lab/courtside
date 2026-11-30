import Foundation
import Testing
@testable import CourtsideCore

struct GeoTests {
    @Test func haversineDistance() {
        let berlin = GeoPoint(latitude: 52.5200, longitude: 13.4050)
        let munich = GeoPoint(latitude: 48.1374, longitude: 11.5755)
        #expect(abs(berlin.distanceKm(to: munich) - 504) < 3)
        #expect(berlin.distanceKm(to: berlin) == 0)
        #expect(NearbyFinder.distanceText(0.4) == "< 1 km")
        #expect(NearbyFinder.distanceText(22.6) == "23 km")
    }
}

struct NearbyPeriodTests {
    // GameFactory.now = Saturday 2026-11-28 12:00 Berlin
    let saturday = GameFactory.now
    let day = GameFactory.day

    @Test func today() {
        let interval = NearbyPeriod.today.interval(now: saturday)
        #expect(BerlinTime.dateTime(interval.start) == "28.11.2026, 00:00")
        #expect(BerlinTime.dateTime(interval.end) == "29.11.2026, 00:00")
    }

    @Test func weekendFromSaturdayStartsToday() {
        let interval = NearbyPeriod.weekend.interval(now: saturday)
        #expect(BerlinTime.dateTime(interval.start) == "28.11.2026, 00:00")
        #expect(BerlinTime.dateTime(interval.end) == "30.11.2026, 00:00")
    }

    @Test func weekendFromWednesdayIsFridayToSunday() {
        let wednesday = saturday - 3 * day
        let interval = NearbyPeriod.weekend.interval(now: wednesday)
        #expect(BerlinTime.dateTime(interval.start) == "27.11.2026, 00:00")
        #expect(BerlinTime.dateTime(interval.end) == "30.11.2026, 00:00")
    }

    @Test func weekendOnSundayAndMonday() {
        let sunday = NearbyPeriod.weekend.interval(now: saturday + day)
        #expect(BerlinTime.dateTime(sunday.start) == "29.11.2026, 00:00")
        #expect(BerlinTime.dateTime(sunday.end) == "30.11.2026, 00:00")
        let monday = NearbyPeriod.weekend.interval(now: saturday + 2 * day)
        #expect(BerlinTime.dateTime(monday.start) == "04.12.2026, 00:00")
        #expect(BerlinTime.dateTime(monday.end) == "07.12.2026, 00:00")
    }

    @Test func sevenDaysAndCustom() {
        let seven = NearbyPeriod.sevenDays.interval(now: saturday)
        #expect(seven.duration == 7 * day)
        let custom = NearbyPeriod.custom(start: saturday + 5 * day, end: saturday + 2 * day).interval(now: saturday)
        #expect(BerlinTime.dateTime(custom.start) == "30.11.2026, 00:00")
        #expect(BerlinTime.dateTime(custom.end) == "04.12.2026, 00:00")
    }
}

struct NearbyFinderTests {
    let now = GameFactory.now
    let viersen = GeoPoint(latitude: 51.2556, longitude: 6.3947)
    let munich = GeoPoint(latitude: 48.1374, longitude: 11.5755)

    func realData() throws -> StaticData {
        try StaticData.decode(from: Data(contentsOf: Fixtures.bundledClubsJSONURL))
    }

    /// One upcoming home game for every club with a known arena.
    func homeGames(_ data: StaticData, tipOff: Date) -> [Game] {
        data.clubs.enumerated().map { index, club in
            GameFactory.game("g\(index)", league: club.league, home: club.id, away: "x", tipOff: tipOff, venueId: club.venueId)
        }
    }

    @Test func viersenWithin75KmFindsCologneEssenBochumHerne() throws {
        let data = try realData()
        let filter = NearbyFilter(center: viersen, radiusKm: 75, period: .sevenDays)
        let found = NearbyFinder.games(homeGames(data, tipOff: now + GameFactory.day), data: data, filter: filter, favoriteClubIds: [], now: now)
        let clubs = Set(found.map(\.game.homeClubId))
        #expect(clubs == ["proa-rheinstars-koeln", "proa-etb-miners-essen", "proa-sparkassenstars-bochum", "dbbl1-herner-tc-women"])
        #expect(found.allSatisfy { $0.distanceKm <= 75 })

        let wider = NearbyFinder.games(homeGames(data, tipOff: now + GameFactory.day), data: data,
                                       filter: NearbyFilter(center: viersen, radiusKm: 100), favoriteClubIds: [], now: now)
        #expect(Set(wider.map(\.game.homeClubId)).isSuperset(of: ["bbl-bonn", "bbl-phoenix-hagen"]))
    }

    @Test func switchingToMunichChangesTheList() throws {
        let data = try realData()
        let found = NearbyFinder.games(homeGames(data, tipOff: now + GameFactory.day), data: data,
                                       filter: NearbyFilter(center: munich, radiusKm: 75), favoriteClubIds: [], now: now)
        #expect(found.map(\.game.homeClubId) == ["bbl-bayern-muenchen-basketball"])
    }

    @Test func filtersLeaguePeriodStatusAndMarksFavorites() throws {
        let data = try realData()
        let games = [
            GameFactory.game("in", league: .proA, home: "proa-rheinstars-koeln", away: "y", tipOff: now + GameFactory.day, venueId: "venue-proa-rheinstars-koeln"),
            GameFactory.game("later", league: .proA, home: "proa-rheinstars-koeln", away: "y", tipOff: now + 10 * GameFactory.day, venueId: "venue-proa-rheinstars-koeln"),
            GameFactory.game("finished", league: .proA, home: "proa-etb-miners-essen", away: "y", tipOff: now - GameFactory.hour, status: .finished, venueId: "venue-proa-etb-miners-essen"),
            GameFactory.game("live", league: .dbbl1, home: "dbbl1-herner-tc-women", away: "y", tipOff: now - GameFactory.hour, status: .live(period: 2, clock: nil), venueId: "venue-dbbl1-herner-tc-women"),
            GameFactory.game("no-venue", league: .proA, home: "x", away: "y", tipOff: now + GameFactory.day)
        ]
        let all = NearbyFinder.games(games, data: data, filter: NearbyFilter(center: viersen, radiusKm: 75, period: .sevenDays),
                                     favoriteClubIds: ["dbbl1-herner-tc-women"], now: now)
        #expect(all.map(\.id) == ["live", "in"])
        #expect(all.first?.isFavorite == true)
        #expect(all.last?.isFavorite == false)

        let proAOnly = NearbyFinder.games(games, data: data, filter: NearbyFilter(center: viersen, radiusKm: 75, period: .sevenDays, leagues: [.proA]),
                                          favoriteClubIds: [], now: now)
        #expect(proAOnly.map(\.id) == ["in"])

        let today = NearbyFinder.games(games, data: data, filter: NearbyFilter(center: viersen, radiusKm: 75, period: .today),
                                       favoriteClubIds: [], now: now)
        #expect(today.map(\.id) == ["live"])
    }

    @Test func pinsGroupGamesPerArena() throws {
        let data = try realData()
        let venue = "venue-proa-rheinstars-koeln"
        let games = [
            GameFactory.game("b", league: .proA, home: "proa-rheinstars-koeln", away: "y", tipOff: now + 3 * GameFactory.day, venueId: venue),
            GameFactory.game("a", league: .proA, home: "proa-rheinstars-koeln", away: "z", tipOff: now + GameFactory.day, venueId: venue),
            GameFactory.game("c", league: .proA, home: "proa-etb-miners-essen", away: "z", tipOff: now + GameFactory.day, venueId: "venue-proa-etb-miners-essen")
        ]
        let found = NearbyFinder.games(games, data: data, filter: NearbyFilter(center: viersen), favoriteClubIds: [], now: now)
        let pins = NearbyFinder.pins(found)
        #expect(pins.count == 2)
        #expect(pins.first?.venue.id == venue)  // Köln is closer than Essen
        #expect(pins.first?.nextGame?.id == "a")
        #expect(pins.first?.games.count == 2)
    }
}

struct BasketballPlacesTests {
    let muelheim = GeoPoint(latitude: 51.4275, longitude: 6.8825)

    @Test func parsesOverpassElements() throws {
        let places = try OverpassParser.parse(loadFixture("overpass-basketball"))
        #expect(places.map(\.id) == ["osm-node-1001", "osm-way-2002", "osm-way-3003"])
        let court = places[0]
        #expect(court.kind == .court)
        #expect(court.name == nil)
        #expect(court.displayName == "Freiplatz")
        #expect(court.hoops == 2)
        #expect(court.isLit == true)
        #expect(court.surface == "Asphalt")
        #expect(court.source == "OpenStreetMap")
        let hall = places[1]
        #expect(hall.kind == .hall)
        #expect(hall.name == "Sporthalle Beispiel")
        #expect(hall.coordinate == GeoPoint(latitude: 51.43, longitude: 6.88))
        #expect(hall.address == "Beispielstraße 5, 45468 Mülheim an der Ruhr")
        // A covered pitch counts as hall.
        #expect(places[2].kind == .hall)
    }

    @Test func queryContainsRadiusAndBasketballFilters() {
        let query = OverpassQuery.basketball(around: muelheim, radiusMeters: 5000)
        #expect(query.contains("(around:5000,51.4275,6.8825)"))
        #expect(query.contains("\"leisure\"=\"pitch\""))
        #expect(query.contains("basketball"))
        #expect(query.contains("out center tags"))
    }

    @Test func providerPostsFormEncodedQuery() async throws {
        let http = StubHTTPClient.fixture("overpass-basketball")
        let places = try await OverpassPlacesProvider(http: http).places(around: muelheim, radiusKm: 5)
        #expect(places.count == 3)
        let url = try #require(http.recorder.recordedURLs.first)
        #expect(url.host == "overpass-api.de")
        let body = try #require(http.recorder.recordedBodies.first.flatMap { String(data: $0, encoding: .utf8) })
        #expect(body.hasPrefix("data=%5Bout%3Ajson%5D"))
        #expect(!body.contains(" ") && !body.contains("\n") && !body.contains("&"))
        #expect(body.contains("around%3A5000%2C51.4275%2C6.8825"))
    }

    @Test func providerFallsBackToNextServer() async throws {
        let http = StubHTTPClient { url in
            switch url.host {
            case "overpass-api.de": throw URLError(.networkConnectionLost)
            case "overpass.kumi.systems": return (Data("<html>busy</html>".utf8), 200)
            default: return (try loadFixture("overpass-muelheim"), 200)
            }
        }
        let places = try await OverpassPlacesProvider(http: http).places(around: muelheim, radiusKm: 5)
        #expect(places.count == 13)
        #expect(http.recorder.recordedURLs.map(\.host) == ["overpass-api.de", "overpass.kumi.systems", "overpass.private.coffee"])
        #expect(!OverpassPlacesProvider.defaultEndpoints.contains { $0.host?.contains("mail.ru") == true })

        let mixed = StubHTTPClient { url in
            if url.host == "overpass-api.de" { throw URLError(.timedOut) }
            return (Data(), 503)
        }
        do {
            _ = try await OverpassPlacesProvider(http: mixed).places(around: muelheim, radiusKm: 5)
            Issue.record("expected an error")
        } catch let error as OverpassError {
            let text = error.errorDescription ?? ""
            #expect(text.contains("overpass-api.de:") && text.contains("overpass.kumi.systems: HTTP 503"))
        }

        let failing = StubHTTPClient { _ in (Data(), 429) }
        await #expect(throws: GameDataError.http(status: 429)) {
            _ = try await OverpassPlacesProvider(http: failing).places(around: muelheim, radiusKm: 5)
        }
    }

    @Test func parsesRealMuelheimResponse() throws {
        // Real answer of a public Overpass instance for Mülheim an der Ruhr, 5 km (30.11.2026).
        // Data © OpenStreetMap contributors, ODbL.
        let places = try OverpassParser.parse(loadFixture("overpass-muelheim"))
        #expect(places.count == 13)
        #expect(places.allSatisfy { $0.kind == .court && $0.source == "OpenStreetMap" })
        #expect(places.allSatisfy { muelheim.distanceKm(to: $0.coordinate) <= 5.1 })
        #expect(places.contains { $0.surface == "Asphalt" && $0.isLit == false })
        #expect(places.contains { $0.hoops == 1 })
    }

    @Test func combineRemovesDuplicatesAndSortsByDistance() {
        let curated = BasketballPlace(id: "c", name: "Center", kind: .center, coordinate: GeoPoint(latitude: 51.4354, longitude: 6.8809), source: "Courtside")
        let duplicate = BasketballPlace(id: "o1", name: "Halle", kind: .hall, coordinate: GeoPoint(latitude: 51.4355, longitude: 6.8810), source: "OpenStreetMap")
        let near = BasketballPlace(id: "o2", name: nil, kind: .court, coordinate: GeoPoint(latitude: 51.4280, longitude: 6.8830), source: "OpenStreetMap")
        let far = BasketballPlace(id: "o3", name: nil, kind: .court, coordinate: GeoPoint(latitude: 52.0, longitude: 7.5), source: "OpenStreetMap")
        let result = PlaceFinder.combine(curated: [curated], osm: [duplicate, near, far], center: muelheim, radiusKm: 10)
        #expect(result.map(\.id) == ["o2", "c"])
    }

    @Test func bundledPlacesAreValid() throws {
        let url = Fixtures.bundledClubsJSONURL.deletingLastPathComponent().appendingPathComponent("places.json")
        let places = try CuratedPlacesFile.decode(from: Data(contentsOf: url))
        #expect(!places.isEmpty)
        #expect(Set(places.map(\.id)).count == places.count)
        for place in places {
            #expect(StaticDataValidator.latitudeRange.contains(place.coordinate.latitude), "\(place.id)")
            #expect(StaticDataValidator.longitudeRange.contains(place.coordinate.longitude), "\(place.id)")
            for link in [place.website, place.bookingURL].compactMap({ $0 }) {
                #expect(StaticDataValidator.isValidWebURL(link), "\(place.id): \(link)")
            }
        }
        let orange = try #require(places.first { $0.id == "curated-orangedna-muelheim" })
        #expect(muelheim.distanceKm(to: orange.coordinate) < 2)
    }
}
