import CoreLocation
import MapKit
import Observation
import CourtsideCore

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// Current position, requested once per call ("When In Use", accuracy ~1 km).
@MainActor
@Observable
final class LocationService: NSObject, CLLocationManagerDelegate {
    private(set) var status: CLAuthorizationStatus
    private(set) var location: GeoPoint?
    private(set) var errorMessage: String?
    private(set) var isLocating = false

    @ObservationIgnored private let manager: CLLocationManager

    override init() {
        let manager = CLLocationManager()
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        self.manager = manager
        self.status = manager.authorizationStatus
        super.init()
        manager.delegate = self
    }

    var isAuthorized: Bool {
        status == .authorizedWhenInUse || status == .authorizedAlways
    }

    var isDenied: Bool {
        status == .denied || status == .restricted
    }

    func requestLocation() {
        errorMessage = nil
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isLocating = true
            manager.requestLocation()
        default:
            errorMessage = "Der Standort ist nicht freigegeben. Du kannst das in den iOS-Einstellungen unter Courtside ändern oder einen Ort suchen."
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            let wasUndetermined = self.status == .notDetermined
            self.status = status
            if wasUndetermined && (status == .authorizedWhenInUse || status == .authorizedAlways) {
                self.requestLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        let point = GeoPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
        Task { @MainActor in
            self.location = point
            self.isLocating = false
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let message = error.localizedDescription
        Task { @MainActor in
            self.errorMessage = "Der Standort konnte nicht bestimmt werden. (\(message))"
            self.isLocating = false
        }
    }
}

struct PlaceSearchResult: Identifiable, Sendable, Hashable {
    let id = UUID()
    let name: String
    let subtitle: String?
    let point: GeoPoint
}

/// Free-text place search ("Hamburg", "Mülheim an der Ruhr") with MapKit.
@MainActor
@Observable
final class PlaceSearch {
    private(set) var results: [PlaceSearchResult] = []
    private(set) var isSearching = false
    private(set) var errorMessage: String?

    @ObservationIgnored private var activeSearch: MKLocalSearch?

    func search(_ text: String) {
        activeSearch?.cancel()
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            results = []
            return
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = [.address, .pointOfInterest]
        // Prefer results in Germany.
        request.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 51.1, longitude: 10.4),
            span: MKCoordinateSpan(latitudeDelta: 9, longitudeDelta: 11)
        )
        let search = MKLocalSearch(request: request)
        activeSearch = search
        isSearching = true
        errorMessage = nil
        search.start { response, error in
            let found: [PlaceSearchResult] = response?.mapItems.map { item in
                let coordinate = item.placemark.coordinate
                return PlaceSearchResult(
                    name: item.name ?? query,
                    subtitle: item.placemark.title,
                    point: GeoPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
                )
            } ?? []
            let failed = error != nil
            Task { @MainActor in
                self.results = found
                self.isSearching = false
                self.errorMessage = failed && found.isEmpty ? "Kein Ort gefunden." : nil
            }
        }
    }
}

/// Street and district for places without an address, resolved
/// on the device via Apple's reverse geocoder, one request at a time and cached.
@MainActor
@Observable
final class PlaceAddressResolver {
    private(set) var addresses: [String: String] = [:]

    @ObservationIgnored private var pending: [BasketballPlace] = []
    @ObservationIgnored private var requested: Set<String> = []
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private let geocoder = CLGeocoder()

    func address(for place: BasketballPlace) -> String? {
        place.address ?? addresses[place.id]
    }

    func request(_ place: BasketballPlace) {
        guard place.address == nil, !requested.contains(place.id) else { return }
        requested.insert(place.id)
        pending.append(place)
        if !isRunning {
            Task { await run() }
        }
    }

    private func run() async {
        isRunning = true
        defer { isRunning = false }
        while !pending.isEmpty {
            let place = pending.removeFirst()
            if let text = await reverseGeocode(place.coordinate) {
                addresses[place.id] = text
            }
        }
    }

    private func reverseGeocode(_ point: GeoPoint) async -> String? {
        let location = CLLocation(latitude: point.latitude, longitude: point.longitude)
        let geocoder = self.geocoder
        return await withCheckedContinuation { continuation in
            geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "de_DE")) { placemarks, _ in
                let placemark = placemarks?.first
                let street = placemark?.thoroughfare ?? placemark?.name
                let area = placemark?.subLocality ?? placemark?.locality
                let text = [street, area].compactMap { $0 }.joined(separator: ", ")
                continuation.resume(returning: text.isEmpty ? nil : text)
            }
        }
    }
}

/// Basketball courts and halls from Apple Maps (MapKit), no third-party server.
/// iOS 18+: points of interest of the category "basketball"; additionally a text search
/// for "Basketball" (on iOS 17 filtered to names containing "basket").
@MainActor
final class ApplePlacesSearch {
    nonisolated static let sourceName = "Apple Karten"

    func places(around center: GeoPoint, radiusKm: Double) async throws -> [BasketballPlace] {
        var results: [BasketballPlace] = []
        var lastError: (any Error)?

        if #available(iOS 18.0, *) {
            let request = MKLocalPointsOfInterestRequest(center: center.coordinate, radius: radiusKm * 1000)
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.basketball])
            do {
                results += try await run(MKLocalSearch(request: request), requireBasketInName: false)
            } catch {
                lastError = error
            }
        }

        for query in ["Basketball", "Basketballplatz"] {
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = query
            request.resultTypes = .pointOfInterest
            request.region = MKCoordinateRegion(
                center: center.coordinate,
                latitudinalMeters: radiusKm * 2000,
                longitudinalMeters: radiusKm * 2000
            )
            var requireBasketInName = true
            if #available(iOS 18.0, *) {
                request.regionPriority = .required
                request.pointOfInterestFilter = MKPointOfInterestFilter(including: [.basketball])
                requireBasketInName = false
            }
            do {
                results += try await run(MKLocalSearch(request: request), requireBasketInName: requireBasketInName)
            } catch {
                lastError = error
            }
        }

        if results.isEmpty, let lastError {
            throw lastError
        }
        var seen: Set<String> = []
        return results.filter { seen.insert($0.id).inserted }
    }

    private func run(_ search: MKLocalSearch, requireBasketInName: Bool) async throws -> [BasketballPlace] {
        try await withCheckedThrowingContinuation { continuation in
            search.start { response, error in
                if let error {
                    let nsError = error as NSError
                    if nsError.domain == MKErrorDomain && nsError.code == Int(MKError.Code.placemarkNotFound.rawValue) {
                        continuation.resume(returning: [])
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                let places = (response?.mapItems ?? []).compactMap { item in
                    Self.place(from: item, requireBasketInName: requireBasketInName)
                }
                continuation.resume(returning: places)
            }
        }
    }

    nonisolated static func place(from item: MKMapItem, requireBasketInName: Bool) -> BasketballPlace? {
        if item.pointOfInterestCategory == .store { return nil }
        let name = item.name
        let lowercased = (name ?? "").lowercased()
        if requireBasketInName && !lowercased.contains("basket") { return nil }
        let placemark = item.placemark
        let coordinate = placemark.coordinate
        let street = [placemark.thoroughfare, placemark.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        let city = [placemark.postalCode, placemark.locality].compactMap { $0 }.joined(separator: " ")
        let address = [street, city].filter { !$0.isEmpty }.joined(separator: ", ")
        let isHall = ["halle", "arena", "dome", "center", "centre", "gym"].contains { lowercased.contains($0) }
        return BasketballPlace(
            id: "apple-\(Int((coordinate.latitude * 10_000).rounded()))-\(Int((coordinate.longitude * 10_000).rounded()))",
            name: name,
            kind: isHall ? .hall : .court,
            coordinate: GeoPoint(latitude: coordinate.latitude, longitude: coordinate.longitude),
            address: address.isEmpty ? nil : address,
            website: item.url,
            source: sourceName
        )
    }
}
