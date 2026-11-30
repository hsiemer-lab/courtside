import SwiftUI
import MapKit
import CourtsideCore

/// Games of all leagues around the current location or a searched place, plus basketball
/// courts and halls. List and map share one filter state.
struct NearbyView: View {
    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @State private var model = NearbyModel()
    @State private var location = LocationService()
    @State private var addresses = PlaceAddressResolver()
    @State private var isChoosingLocation = false
    @State private var isEditingCustomRange = false
    @State private var selectedPlace: NearbyPlace?

    private var center: GeoPoint? {
        model.center(currentLocation: location.location)
    }

    private var nearbyGames: [NearbyGame] {
        guard let center else { return [] }
        return NearbyFinder.games(
            Array(repository.games.values),
            data: context.staticData,
            filter: model.filter(center: center),
            favoriteClubIds: context.preferences.favoriteClubIds,
            now: Date()
        )
    }

    private struct PlacesKey: Hashable {
        let center: GeoPoint?
        let radius: Int
        let showsPlaces: Bool
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                controls
                Divider()
                if let center {
                    switch model.mode {
                    case .list:
                        NearbyListView(model: model, games: nearbyGames, selectedPlace: $selectedPlace)
                    case .map:
                        NearbyMapView(model: model, center: center, games: nearbyGames, selectedPlace: $selectedPlace)
                    }
                } else {
                    noLocation
                }
            }
            .navigationTitle("In der Nähe")
            .navigationBarTitleDisplayMode(.inline)
            .appRoutes()
            .sheet(isPresented: $isChoosingLocation) {
                LocationPickerView(model: model, location: location)
            }
            .sheet(isPresented: $isEditingCustomRange) {
                CustomRangeView(model: model)
            }
            .sheet(item: $selectedPlace) { place in
                PlaceDetailView(place: place)
            }
        }
        .environment(addresses)
        .onAppear {
            model.applyDefaults(context.preferences)
            if location.isAuthorized && location.location == nil {
                location.requestLocation()
            }
        }
        .task {
            await repository.refresh(leagues: Set(LeagueID.allCases), includeToday: false)
        }
        .task(id: PlacesKey(center: center, radius: model.radiusKm, showsPlaces: model.showsPlaces)) {
            if let center {
                await model.loadPlaces(center: center)
            }
        }
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 10) {
            HStack {
                Button {
                    isChoosingLocation = true
                } label: {
                    Label(model.sourceTitle, systemImage: model.source == .current ? "location.fill" : "mappin.and.ellipse")
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)
                .accessibilityHint("Ort ändern")
                Spacer(minLength: 8)
                Picker("Ansicht", selection: $model.mode) {
                    ForEach(NearbyModel.Mode.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 170)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        Picker("Umkreis", selection: $model.radiusKm) {
                            ForEach(NearbyFilter.radiusOptions, id: \.self) { Text("\($0) km").tag($0) }
                        }
                    } label: {
                        FilterChip(title: "\(model.radiusKm) km", systemImage: "scope")
                    }
                    Menu {
                        Button("Heute") { model.period = .today }
                        Button("Dieses Wochenende") { model.period = .weekend }
                        Button("7 Tage") { model.period = .sevenDays }
                        Button("Eigener Zeitraum …") { isEditingCustomRange = true }
                    } label: {
                        FilterChip(title: model.period.label, systemImage: "calendar")
                    }
                    Menu {
                        ForEach(context.staticData.orderedLeagues) { league in
                            Button {
                                model.toggleLeague(league.id)
                            } label: {
                                if model.leagues.contains(league.id) {
                                    Label(league.shortName, systemImage: "checkmark")
                                } else {
                                    Text(league.shortName)
                                }
                            }
                        }
                    } label: {
                        FilterChip(title: leaguesTitle, systemImage: "line.3.horizontal.decrease.circle")
                    }
                    Button {
                        model.showsPlaces.toggle()
                    } label: {
                        FilterChip(title: "Plätze", systemImage: "basketball", isActive: model.showsPlaces)
                    }
                    .accessibilityValue(model.showsPlaces ? "eingeblendet" : "ausgeblendet")
                }
                .padding(.horizontal)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 10)
        .padding(.horizontal, 0)
        .background(.bar)
    }

    private var leaguesTitle: String {
        if model.leagues.count == LeagueID.allCases.count { return "Alle Ligen" }
        return context.staticData.orderedLeagues.filter { model.leagues.contains($0.id) }.map(\.shortName).joined(separator: ", ")
    }

    // MARK: - No location

    private var noLocation: some View {
        ContentUnavailableView {
            Label("Wo bist du?", systemImage: "location.slash")
        } description: {
            if location.isLocating {
                Text("Standort wird bestimmt …")
            } else if let message = location.errorMessage {
                Text(message)
            } else {
                Text("Gib deinen Standort frei oder suche einen Ort, zum Beispiel das Ziel deiner nächsten Reise.")
            }
        } actions: {
            if !location.isDenied {
                Button("Standort verwenden") { location.requestLocation() }
                    .buttonStyle(.borderedProminent)
            }
            Button("Ort suchen") { isChoosingLocation = true }
                .buttonStyle(.bordered)
        }
    }
}

struct FilterChip: View {
    let title: String
    let systemImage: String
    var isActive = true

    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.subheadline)
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(isActive ? AnyShapeStyle(.tint.opacity(0.15)) : AnyShapeStyle(.quaternary)))
            .foregroundStyle(isActive ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    }
}

// MARK: - List

private struct NearbyListView: View {
    let model: NearbyModel
    let games: [NearbyGame]
    @Binding var selectedPlace: NearbyPlace?

    @Environment(GameRepository.self) private var repository

    private struct DaySection: Identifiable {
        let day: Date
        let games: [NearbyGame]
        var id: Date { day }
    }

    private var days: [DaySection] {
        let grouped = Dictionary(grouping: games) { BerlinTime.startOfDay($0.game.tipOff) }
        return grouped.keys.sorted().map { DaySection(day: $0, games: grouped[$0] ?? []) }
    }

    var body: some View {
        List {
            if let message = repository.errorMessage {
                Section {
                    LoadErrorBanner(message: message) { [repository] in
                        await repository.refresh(leagues: Set(LeagueID.allCases), includeToday: true)
                    }
                }
            }
            if games.isEmpty {
                Section {
                    Text(repository.isLoading
                         ? "Spiele werden geladen …"
                         : "Keine Spiele im Umkreis von \(model.radiusKm) km im Zeitraum „\(model.period.label)“.")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(days) { section in
                Section(BerlinTime.longDay(section.day)) {
                    ForEach(section.games) { item in
                        NavigationLink(value: Route.game(item.game.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                GameRow(game: item.game, showsDate: false, showsLeague: true)
                                Label(locationText(item), systemImage: "mappin.and.ellipse")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .listRowBackground(item.isFavorite ? Color.accentColor.opacity(0.08) : nil)
                    }
                }
            }
            if model.showsPlaces {
                PlacesSection(model: model, selectedPlace: $selectedPlace)
            }
            Section {
                DataStatusView()
            }
        }
        .refreshable {
            await repository.refresh(leagues: Set(LeagueID.allCases), includeToday: true)
        }
    }

    private func locationText(_ item: NearbyGame) -> String {
        let name = item.venue.name ?? item.venue.city ?? "Halle"
        let suffix = item.venueDiffers ? " (Spielort laut Anbieter abweichend)" : ""
        return "\(NearbyFinder.distanceText(item.distanceKm)) · \(name)\(suffix)"
    }
}

private struct PlacesSection: View {
    let model: NearbyModel
    @Binding var selectedPlace: NearbyPlace?

    var body: some View {
        Section {
            if model.isLoadingPlaces && model.places.isEmpty {
                HStack {
                    ProgressView()
                    Text("Plätze werden geladen …").foregroundStyle(.secondary)
                }
            } else if model.places.isEmpty {
                Text("Keine Basketball-Orte gefunden.")
                    .foregroundStyle(.secondary)
            }
            ForEach(model.places.prefix(30)) { item in
                Button {
                    selectedPlace = item
                } label: {
                    PlaceRow(item: item)
                }
                .buttonStyle(.plain)
            }
            if let error = model.placesError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
        } header: {
            Text("Basketball-Orte bis \(Int(model.placesRadiusKm)) km")
        } footer: {
            Text("Plätze und Hallen aus Apple Karten, besondere Orte aus der Courtside-Liste. Kleine Freiplätze fehlen dort manchmal.")
        }
    }
}

struct PlaceRow: View {
    let item: NearbyPlace

    @Environment(PlaceAddressResolver.self) private var addresses

    var body: some View {
        HStack(spacing: 12) {
            PlaceIcon(kind: item.place.kind)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.place.displayName)
                    .lineLimit(1)
                Text(addresses.address(for: item.place) ?? "Adresse wird ermittelt …")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Text(NearbyFinder.distanceText(item.distanceKm))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .onAppear { addresses.request(item.place) }
    }
}

struct PlaceIcon: View {
    let kind: BasketballPlace.Kind

    var body: some View {
        Image(systemName: kind.symbol)
            .font(.subheadline)
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(Circle().fill(kind.color))
            .accessibilityHidden(true)
    }
}

extension BasketballPlace.Kind {
    var symbol: String {
        switch self {
        case .court: "basketball"
        case .hall: "building.2"
        case .center: "star.fill"
        }
    }

    var color: Color {
        switch self {
        case .court: .orange
        case .hall: .blue
        case .center: .purple
        }
    }
}

// MARK: - Map

private struct NearbyMapView: View {
    let model: NearbyModel
    let center: GeoPoint
    let games: [NearbyGame]
    @Binding var selectedPlace: NearbyPlace?

    @Environment(\.appContext) private var context
    @State private var camera: MapCameraPosition = .automatic
    @State private var selection: String?

    private var pins: [VenuePin] { NearbyFinder.pins(games) }

    var body: some View {
        Map(position: $camera, selection: $selection) {
            MapCircle(center: center.coordinate, radius: Double(model.radiusKm) * 1000)
                .foregroundStyle(.tint.opacity(0.06))
                .stroke(.tint.opacity(0.5), lineWidth: 1)
            Annotation(model.sourceTitle, coordinate: center.coordinate) {
                Image(systemName: model.source == .current ? "location.circle.fill" : "mappin.circle.fill")
                    .font(.title)
                    .foregroundStyle(.tint)
                    .background(Circle().fill(.background))
            }
            ForEach(pins) { pin in
                Annotation(pin.venue.name ?? "Halle", coordinate: pin.coordinate.coordinate) {
                    ClubLogo(club: pin.nextGame.flatMap { context.staticData.club($0.game.homeClubId) }, size: 34)
                        .padding(4)
                        .background(Circle().fill(.background))
                        .overlay(Circle().strokeBorder(pin.games.contains(where: \.isFavorite) ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2))
                        .shadow(radius: 2)
                }
                .tag("venue:\(pin.id)")
            }
            if model.showsPlaces {
                ForEach(model.places) { item in
                    Marker(item.place.displayName, systemImage: item.place.kind.symbol, coordinate: item.place.coordinate.coordinate)
                        .tint(item.place.kind.color)
                        .tag("place:\(item.id)")
                }
            }
        }
        .mapControls {
            MapCompass()
            MapScaleView()
        }
        .safeAreaInset(edge: .bottom) {
            selectionCard
        }
        .onAppear { focus() }
        .onChange(of: center) { _, _ in focus() }
        .onChange(of: model.radiusKm) { _, _ in focus() }
    }

    private func focus() {
        let meters = Double(model.radiusKm) * 2200
        camera = .region(MKCoordinateRegion(center: center.coordinate, latitudinalMeters: meters, longitudinalMeters: meters))
    }

    @ViewBuilder
    private var selectionCard: some View {
        if let selection, selection.hasPrefix("venue:"),
           let pin = pins.first(where: { "venue:\($0.id)" == selection }) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(pin.venue.name ?? "Halle").font(.headline)
                    Spacer()
                    Text(NearbyFinder.distanceText(pin.distanceKm)).foregroundStyle(.secondary)
                }
                ForEach(pin.games.prefix(3)) { item in
                    NavigationLink(value: Route.game(item.game.id)) {
                        GameRow(game: item.game, showsDate: true, showsLeague: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
            .background(RoundedRectangle(cornerRadius: 16).fill(.regularMaterial))
            .padding()
        } else if let selection, selection.hasPrefix("place:"),
                  let item = model.places.first(where: { "place:\($0.id)" == selection }) {
            Button {
                selectedPlace = item
            } label: {
                PlaceRow(item: item)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(.regularMaterial))
            }
            .buttonStyle(.plain)
            .padding()
        }
    }
}

// MARK: - Sheets

private struct LocationPickerView: View {
    let model: NearbyModel
    let location: LocationService

    @Environment(\.dismiss) private var dismiss
    @State private var search = PlaceSearch()
    @State private var query = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        model.source = .current
                        location.requestLocation()
                        dismiss()
                    } label: {
                        Label("Mein Standort", systemImage: "location.fill")
                    }
                    if let message = location.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if search.isSearching {
                    Section { ProgressView() }
                } else if let message = search.errorMessage {
                    Section { Text(message).foregroundStyle(.secondary) }
                }
                if !search.results.isEmpty {
                    Section("Orte") {
                        ForEach(search.results) { result in
                            Button {
                                model.source = .place(name: result.name, point: result.point)
                                dismiss()
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(result.name)
                                    if let subtitle = result.subtitle {
                                        Text(subtitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ort suchen, z. B. Hamburg")
            .onSubmit(of: .search) { search.search(query) }
            .navigationTitle("Ort wählen")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
            }
        }
    }
}

private struct CustomRangeView: View {
    let model: NearbyModel

    @Environment(\.dismiss) private var dismiss
    @State private var start = Date()
    @State private var end = Date().addingTimeInterval(3 * 86400)

    var body: some View {
        NavigationStack {
            Form {
                DatePicker("Von", selection: $start, displayedComponents: .date)
                DatePicker("Bis", selection: $end, in: start..., displayedComponents: .date)
            }
            .environment(\.timeZone, BerlinTime.timeZone)
            .navigationTitle("Eigener Zeitraum")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Übernehmen") {
                        model.period = .custom(start: start, end: end)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct PlaceDetailView: View {
    let place: NearbyPlace

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(PlaceAddressResolver.self) private var addresses
    @State private var safariLink: IdentifiedURL?

    private var venue: Venue {
        Venue(id: place.id, name: place.place.name, latitude: place.place.coordinate.latitude, longitude: place.place.coordinate.longitude)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        PlaceIcon(kind: place.place.kind)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.place.displayName).font(.headline)
                            Text("\(place.place.kind.label) · \(NearbyFinder.distanceText(place.distanceKm))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    if let address = addresses.address(for: place.place) {
                        Label(address, systemImage: "mappin.and.ellipse")
                    }
                    Map(initialPosition: .region(MKCoordinateRegion(center: place.place.coordinate.coordinate, latitudinalMeters: 600, longitudinalMeters: 600))) {
                        Marker(place.place.displayName, systemImage: place.place.kind.symbol, coordinate: place.place.coordinate.coordinate)
                            .tint(place.place.kind.color)
                    }
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }

                let details = detailLines
                if !details.isEmpty {
                    Section("Details") {
                        ForEach(details, id: \.0) { label, value in
                            LabeledContent(label, value: value)
                        }
                    }
                }
                if let notes = place.place.notes {
                    Section("Angebot") {
                        Text(notes)
                    }
                }

                Section {
                    if let url = GamePresentation.directionsURL(to: venue) {
                        Button { openURL(url) } label: { Label("Route", systemImage: "car") }
                    }
                    if let booking = place.place.bookingURL {
                        Button { safariLink = IdentifiedURL(url: booking) } label: { Label("Court buchen", systemImage: "calendar.badge.clock") }
                    }
                    if let website = place.place.website {
                        Button { safariLink = IdentifiedURL(url: website) } label: { Label("Website", systemImage: "safari") }
                    }
                } footer: {
                    Text(place.place.source == "Courtside"
                         ? "Quelle: Courtside-Ortsliste, Angaben laut Website des Betreibers."
                         : "Quelle: \(place.place.source).")
                }
            }
            .navigationTitle(place.place.kind.label)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fertig") { dismiss() }
                }
            }
            .sheet(item: $safariLink) { link in
                SafariView(url: link.url).ignoresSafeArea()
            }
        }
    }

    private var detailLines: [(String, String)] {
        var lines: [(String, String)] = []
        if let hours = place.place.openingHours { lines.append(("Öffnungszeiten", hours)) }
        if let hoops = place.place.hoops { lines.append(("Körbe", "\(hoops)")) }
        if let surface = place.place.surface { lines.append(("Belag", surface)) }
        if let lit = place.place.isLit { lines.append(("Beleuchtet", lit ? "ja" : "nein")) }
        return lines
    }
}

#Preview {
    NearbyView()
        .previewEnvironment()
}

#Preview("Ort") {
    PlaceDetailView(place: NearbyPlace(
        place: BasketballPlace(
            id: "p", name: "Beispielplatz", kind: .court,
            coordinate: GeoPoint(latitude: 51.25, longitude: 6.39),
            hoops: 2, isLit: true, surface: "Asphalt", source: "Apple Karten"
        ),
        distanceKm: 1.4
    ))
    .environment(PlaceAddressResolver())
}
