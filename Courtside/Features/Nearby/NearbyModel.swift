import Foundation
import Observation
import CourtsideCore

/// Filter state shared by list and map, and the basketball places around the centre.
@MainActor
@Observable
final class NearbyModel {
    enum Source: Equatable {
        case current
        case place(name: String, point: GeoPoint)
    }

    enum Mode: String, CaseIterable, Identifiable {
        case list = "Liste"
        case map = "Karte"

        var id: Self { self }
    }

    var source: Source = .current
    var mode: Mode = .list
    var radiusKm = 75
    var period: NearbyPeriod = .sevenDays
    var leagues: Set<LeagueID> = Set(LeagueID.allCases)
    var showsPlaces = true

    private(set) var places: [NearbyPlace] = []
    private(set) var placesError: String?
    private(set) var isLoadingPlaces = false

    @ObservationIgnored private var didApplyDefaults = false
    @ObservationIgnored private let curatedPlaces: [BasketballPlace]
    @ObservationIgnored private let placesProvider: any PlacesProvider
    @ObservationIgnored private var placesCache: [String: [BasketballPlace]] = [:]

    init(placesProvider: any PlacesProvider = OverpassPlacesProvider()) {
        self.placesProvider = placesProvider
        switch BundleStaticData.loadPlaces() {
        case .success(let places):
            curatedPlaces = places
        case .failure(let error):
            curatedPlaces = []
            placesError = error.localizedDescription
        }
    }

    /// Takes the default radius from the preferences once.
    func applyDefaults(_ preferences: UserPreferences) {
        guard !didApplyDefaults else { return }
        didApplyDefaults = true
        if NearbyFilter.radiusOptions.contains(preferences.nearbyRadiusKm) {
            radiusKm = preferences.nearbyRadiusKm
        }
    }

    func center(currentLocation: GeoPoint?) -> GeoPoint? {
        switch source {
        case .current: currentLocation
        case .place(_, let point): point
        }
    }

    var sourceTitle: String {
        switch source {
        case .current: "Mein Standort"
        case .place(let name, _): name
        }
    }

    func filter(center: GeoPoint) -> NearbyFilter {
        NearbyFilter(center: center, radiusKm: radiusKm, period: period, leagues: leagues)
    }

    func toggleLeague(_ league: LeagueID) {
        if leagues.contains(league) {
            // Keep at least one league.
            if leagues.count > 1 { leagues.remove(league) }
        } else {
            leagues.insert(league)
        }
    }

    var placesRadiusKm: Double {
        min(Double(radiusKm), PlaceFinder.maxRadiusKm)
    }

    func loadPlaces(center: GeoPoint) async {
        guard showsPlaces else { return }
        let radius = placesRadiusKm
        // Round to ~1 km so small GPS changes reuse the result.
        let key = "\((center.latitude * 100).rounded()),\((center.longitude * 100).rounded()),\(radius)"
        if let cached = placesCache[key] {
            places = PlaceFinder.combine(curated: curatedPlaces, osm: cached, center: center, radiusKm: radius)
            return
        }
        isLoadingPlaces = true
        defer { isLoadingPlaces = false }
        do {
            let osm = try await placesProvider.places(around: center, radiusKm: radius)
            placesCache[key] = osm
            places = PlaceFinder.combine(curated: curatedPlaces, osm: osm, center: center, radiusKm: radius)
            placesError = nil
        } catch {
            places = PlaceFinder.combine(curated: curatedPlaces, osm: [], center: center, radiusKm: radius)
            placesError = "Plätze aus OpenStreetMap konnten nicht geladen werden. (\((error as? LocalizedError)?.errorDescription ?? error.localizedDescription))"
        }
    }
}
