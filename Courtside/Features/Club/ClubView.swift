import SwiftUI
import SwiftData
import CourtsideCore

struct ClubView: View {
    let clubId: String

    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @Environment(\.modelContext) private var modelContext
    @Environment(NewsStore.self) private var news
    @State private var safariLink: IdentifiedURL?
    @State private var saveError = ""
    @State private var isShowingSaveError = false
    @State private var showsAllUpcoming = false
    @State private var showsAllResults = false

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
        let results = Array(games.filter { $0.status == .finished }.reversed())
        let stats = ClubSeasonStats.compute(clubId: club.id, games: games, standings: repository.standings[club.league] ?? [])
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
                .listRowBackground(ClubTintedBackground(colorHex: club.primaryColorHex))
                .accessibilityElement(children: .combine)
            }

            Section {
                if let league = context.staticData.league(club.league) {
                    NavigationLink(value: Route.league(league.id)) {
                        LabeledContent("Liga", value: league.name)
                    }
                }
            }

            Section {
                if upcoming.isEmpty {
                    Text(repository.isLoading ? "Wird geladen …" : "Keine anstehenden Spiele.")
                        .foregroundStyle(.secondary)
                }
                ForEach(upcoming.prefix(showsAllUpcoming ? upcoming.count : 3)) { game in
                    NavigationLink(value: Route.game(game.id)) { GameRow(game: game) }
                }
                if upcoming.count > 3 {
                    Button(showsAllUpcoming ? "Weniger anzeigen" : "Alle \(upcoming.count) Spiele anzeigen") {
                        showsAllUpcoming.toggle()
                    }
                }
            } header: {
                SectionTitle(title: "Nächste Spiele", systemImage: "clock")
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

            Section {
                if results.isEmpty {
                    Text("Noch keine Ergebnisse in dieser Saison.")
                        .foregroundStyle(.secondary)
                }
                ForEach(results.prefix(showsAllResults ? results.count : 5)) { game in
                    NavigationLink(value: Route.game(game.id)) { GameRow(game: game) }
                }
                if results.count > 5 {
                    Button(showsAllResults ? "Weniger anzeigen" : "Alle \(results.count) Ergebnisse anzeigen") {
                        showsAllResults.toggle()
                    }
                }
            } header: {
                SectionTitle(title: "Letzte Ergebnisse", systemImage: "flag.checkered")
            }

            if stats.played > 0 {
                Section {
                    SeasonStatsView(stats: stats)
                } header: {
                    SectionTitle(title: "Saisonstatistik", systemImage: "chart.bar.fill")
                } footer: {
                    Text("Berechnet aus \(stats.played) beendeten Spielen der Saison \(context.staticData.season).")
                }
            }

            ClubNewsSection(clubs: [club], safariLink: $safariLink)

            if let league = context.staticData.league(club.league) {
                DemoAdBanner(league: league, placement: "Clubseite")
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
        .task(id: "news-\(club.id)") {
            await news.load([club])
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

private struct SeasonStatsView: View {
    let stats: ClubSeasonStats

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                tile("\(stats.wins):\(stats.losses)", "Bilanz")
                tile(stats.position.map { "\($0)." } ?? "–", "Platz")
                tile(stats.winPercentage.map { "\($0) %" } ?? "–", "Siegquote")
            }
            HStack(spacing: 0) {
                tile(format(stats.pointsPerGame), "Punkte/Spiel")
                tile(format(stats.pointsAgainstPerGame), "Gegner/Spiel")
                tile(stats.averageMargin.map { String(format: "%+.1f", $0) } ?? "–", "Ø Differenz")
            }
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Form (letzte 5)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack(spacing: 4) {
                        ForEach(Array(stats.form.enumerated()), id: \.offset) { _, result in
                            Text(result == .win ? "S" : "N")
                                .font(.caption.weight(.heavy))
                                .foregroundStyle(.white)
                                .frame(width: 24, height: 24)
                                .background(RoundedRectangle(cornerRadius: 6).fill(result == .win ? Color.green : Color.red))
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Form: " + stats.form.map { $0 == .win ? "Sieg" : "Niederlage" }.joined(separator: ", "))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Heim \(stats.homeWins):\(stats.homeLosses) · Auswärts \(stats.awayWins):\(stats.awayLosses)")
                        .font(.footnote.monospacedDigit())
                    if let streak = stats.streakText {
                        Text(streak)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(stats.streak > 0 ? .green : .red)
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func format(_ value: Double?) -> String {
        value.map { String(format: "%.1f", $0) } ?? "–"
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(Theme.scoreboard(24, weight: .heavy))
                .monospacedDigit()
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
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
