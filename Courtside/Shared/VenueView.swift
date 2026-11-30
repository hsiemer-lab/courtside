import SwiftUI
import MapKit
import CourtsideCore

/// Arena name, address and a small map. Missing values are left out.
struct VenueView: View {
    let venue: Venue

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let name = venue.name {
                Text(name)
                    .font(.headline)
            }
            if let street = venue.street {
                Text(street)
            }
            let cityLine = [venue.postalCode, venue.city].compactMap { $0 }.joined(separator: " ")
            if !cityLine.isEmpty {
                Text(cityLine)
            }
            if venue.name == nil && venue.street == nil && cityLine.isEmpty {
                Text("Keine Angaben zur Halle hinterlegt.")
                    .foregroundStyle(.secondary)
            }
            if let latitude = venue.latitude, let longitude = venue.longitude {
                let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
                Map(initialPosition: .region(MKCoordinateRegion(
                    center: coordinate, latitudinalMeters: 800, longitudinalMeters: 800
                ))) {
                    Marker(venue.name ?? "Halle", systemImage: "basketball", coordinate: coordinate)
                }
                .frame(height: 160)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Button that opens Apple Maps with directions, hidden without location data.
struct DirectionsButton: View {
    let venue: Venue

    @Environment(\.openURL) private var openURL

    var body: some View {
        if let url = GamePresentation.directionsURL(to: venue) {
            Button {
                openURL(url)
            } label: {
                Label("Route", systemImage: "car")
            }
        }
    }
}

#Preview {
    List {
        VenueView(venue: PreviewData.staticData.venues[0])
        DirectionsButton(venue: PreviewData.staticData.venues[0])
    }
}
