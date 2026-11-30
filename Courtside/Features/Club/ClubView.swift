import SwiftUI
import SwiftData
import CourtsideCore

struct ClubView: View {
    let clubId: String

    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @Environment(\.modelContext) private var modelContext
    @State private var safariLink: IdentifiedURL?
    @State private var saveError = ""
    @State private var isShowingSaveError = false

    var body: some View {
        Group {
            if let club = context.staticData.club(clubId) {
                content(club)
            } else {
                ContentUnavailableView("Club nicht gefunden", systemImage: "questionmark.circle")
            }
        }
        .sheet(item: $safariLink) { link in
            SafariView(url: link.url)
                .ignoresSafeArea()
        }
        .alert("Speichern fehlgeschlagen", isPresented: $isShowingSaveError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(saveError)
        }
    }

    private func content(_ club: Club) -> some View {
        let games = repository.games(of: club.id)
        let upcoming = games.filter { !$0.status.isOver }
        let results = games.filter { $0.status == .finished }.reversed()
        let isFavorite = context.isFavorite(club.id)

        return List {
            Section {
                VStack(spacing: 10) {
                    ClubLogo(club: club, size: 96)
                        .padding(10)
                        .background(Circle().fill(.white.opacity(0.08)))
                    Text(club.name)
                        .font(Theme.scoreboard(26, weight: .black))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                    if let city = context.staticData.venue(for: club)?.city {
                        Text(city.uppercased())
                            .font(.caption.weight(.heavy).width(.condensed))
                            .foregroundStyle(Theme.scoreOrange)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
                .listRowInsets(EdgeInsets())
                .listRowBackground(ArenaBackground())
                .accessibilityElement(children: .combine)
            }

            Section {
                if let league = context.staticData.league(club.league) {
                    NavigationLink(value: Route.league(league.id)) {
                        LabeledContent("Liga", value: league.name)
                    }
                }
            }

            if let venue = context.staticData.venue(for: club) {
                Section("Halle") {
                    VenueView(venue: venue)
                    DirectionsButton(venue: venue)
                }
            }

            if club.website != nil || club.ticketURL != nil {
                Section("Links") {
                    if let ticketURL = club.ticketURL {
                        Button { safariLink = IdentifiedURL(url: ticketURL) } label: {
                            Label("Tickets", systemImage: "ticket")
                        }
                    }
                    if let website = club.website {
                        Button { safariLink = IdentifiedURL(url: website) } label: {
                            Label("Website", systemImage: "safari")
                        }
                    }
                }
            }

            if club.league.hasRosters {
                Section {
                    if let players = repository.rosters[club.id] {
                        if players.isEmpty {
                            Text("Der Datenanbieter hat für diese Saison noch keinen Kader.")
                                .foregroundStyle(.secondary)
                        }
                        ForEach(players) { player in
                            RosterRow(player: player)
                        }
                    } else if let error = repository.statsErrors[club.id] {
                        Text("Kader nicht verfügbar: \(error)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        HStack {
                            ProgressView()
                            Text("Kader wird geladen …").foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    SectionTitle(title: "Kader", systemImage: "person.3.fill")
                }
            }

            Section("Nächste Spiele") {
                if upcoming.isEmpty {
                    Text(repository.isLoading ? "Wird geladen …" : "Keine anstehenden Spiele.")
                        .foregroundStyle(.secondary)
                }
                ForEach(upcoming) { game in
                    NavigationLink(value: Route.game(game.id)) { GameRow(game: game) }
                }
            }

            if !results.isEmpty {
                Section("Ergebnisse") {
                    ForEach(Array(results)) { game in
                        NavigationLink(value: Route.game(game.id)) { GameRow(game: game) }
                    }
                }
            }

            if let message = repository.errorMessage {
                Section {
                    LoadErrorBanner(message: message) { [repository, league = club.league] in
                        await repository.refresh(leagues: [league], includeToday: true)
                    }
                }
            }

            Section {
                DataStatusView()
            }
        }
        .navigationTitle(club.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    toggleFavorite(club)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                }
                .accessibilityLabel(isFavorite ? "Favorit entfernen" : "Als Favorit markieren")
            }
        }
        .refreshable {
            await repository.refresh(leagues: [club.league], includeToday: true)
        }
        .task(id: club.id) {
            await repository.refresh(leagues: [club.league], includeToday: false)
            await repository.loadRoster(for: club)
        }
    }

    private func toggleFavorite(_ club: Club) {
        var preferences = context.preferences
        if preferences.favoriteClubIds.remove(club.id) == nil {
            preferences.favoriteClubIds.insert(club.id)
            preferences.selectedLeagues.insert(club.league)
        }
        do {
            try PreferencesStore.save(preferences, in: modelContext)
        } catch {
            saveError = "Der Favorit konnte nicht gespeichert werden. (\(error.localizedDescription))"
            isShowingSaveError = true
        }
    }
}

private struct RosterRow: View {
    let player: Player

    var body: some View {
        HStack(spacing: 12) {
            Text(player.number ?? "–")
                .font(Theme.scoreboard(18, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Theme.arena))
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name)
                Text([player.positionLabel, player.age.map { "\($0) Jahre" }, player.country].compactMap { $0 }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        ClubView(clubId: "preview-a")
            .appRoutes()
    }
    .previewEnvironment()
}
