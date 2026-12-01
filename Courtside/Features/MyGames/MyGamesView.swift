import SwiftUI
import CourtsideCore

/// Feed of the favorite clubs: featured game, live, today, next games, last results.
struct MyGamesView: View {
    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @State private var isPlayingShootout = false

    private var feed: GameFeed {
        GameFeed.build(
            games: Array(repository.games.values),
            favoriteClubIds: context.preferences.favoriteClubIds,
            now: Date()
        )
    }

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Meine Spiele")
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            isPlayingShootout = true
                        } label: {
                            Image("AppLogo")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 28, height: 28)
                        }
                        .accessibilityLabel("Mini-Spiel Shootout starten")
                    }
                }
                .appRoutes()
        }
        .fullScreenCover(isPresented: $isPlayingShootout) {
            HoopGameView()
        }
        .task(id: context.favoriteLeagues) {
            await repository.refresh(leagues: context.favoriteLeagues, includeToday: false)
        }
    }

    @ViewBuilder
    private var content: some View {
        if context.preferences.favoriteClubIds.isEmpty {
            ContentUnavailableView(
                "Keine Favoriten",
                systemImage: "basketball",
                description: Text("Wähle unter Einstellungen → „Ligen und Clubs ändern“ deine Lieblingsclubs aus.")
            )
        } else {
            let feed = self.feed
            let featured = feed.live.first ?? feed.today.first(where: { !$0.status.isOver }) ?? feed.upcoming.first
            List {
                if let featured {
                    Section {
                        NavigationLink(value: Route.game(featured.id)) {
                            FeaturedGameCard(game: featured)
                        }
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(ArenaBackground())
                    }
                }
                AreaAlertCard()
                if let message = repository.errorMessage {
                    Section {
                        LoadErrorBanner(message: message) { [repository, leagues = context.favoriteLeagues] in
                            await repository.refresh(leagues: leagues, includeToday: true)
                        }
                    }
                }
                if feed.isEmpty {
                    Section {
                        if repository.isLoading {
                            HStack {
                                ProgressView()
                                Text("Spiele werden geladen …")
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("Für deine Clubs liegen noch keine Spiele vor.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                gameSection("Live", systemImage: "dot.radiowaves.left.and.right", color: .red, feed.live, showsDate: false)
                gameSection("Heute", systemImage: "calendar", feed.today, showsDate: false)
                if let league = adLeague(feed) {
                    DemoAdBanner(league: league, placement: "Feed")
                }
                gameSection("Nächste Spiele", systemImage: "clock", feed.upcoming, showsDate: true)
                gameSection("Letzte Ergebnisse", systemImage: "flag.checkered", feed.recent, showsDate: true)
                Section {
                    DataStatusView()
                }
            }
            .refreshable {
                await repository.refresh(leagues: context.favoriteLeagues, includeToday: true)
            }
        }
    }

    /// League of the featured or first favorite game, for the demo ad slot.
    private func adLeague(_ feed: GameFeed) -> League? {
        let game = feed.live.first ?? feed.today.first ?? feed.upcoming.first ?? feed.recent.first
        return game.flatMap { context.staticData.league($0.league) }
    }

    @ViewBuilder
    private func gameSection(_ title: String, systemImage: String, color: Color = .accentColor, _ games: [Game], showsDate: Bool) -> some View {
        if !games.isEmpty {
            Section {
                ForEach(games) { game in
                    NavigationLink(value: Route.game(game.id)) {
                        GameRow(game: game, showsDate: showsDate, showsLeague: true)
                    }
                }
            } header: {
                SectionTitle(title: title, systemImage: systemImage, color: color)
            }
        }
    }
}

/// Large card for the live or next game of the favorites, on an arena surface.
private struct FeaturedGameCard: View {
    let game: Game

    @Environment(\.appContext) private var context

    var body: some View {
        let homeName = context.teamName(game.homeClubId, fallback: game.homeTeamName)
        let awayName = context.teamName(game.awayClubId, fallback: game.awayTeamName)
        VStack(spacing: 12) {
            HStack {
                Text(game.status.isLive ? "Jetzt live" : "Nächstes Spiel")
                    .font(.caption.weight(.heavy).width(.condensed))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.scoreOrange)
                Spacer()
                if let league = context.staticData.league(game.league) {
                    Text(league.shortName)
                        .font(.caption.weight(.heavy).width(.condensed))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }
            HStack(spacing: 10) {
                team(game.homeClubId, homeName)
                VStack(spacing: 4) {
                    if game.status.isLive, let home = game.homeScore, let away = game.awayScore {
                        Text("\(home) : \(away)")
                            .font(Theme.scoreboard(36, weight: .black))
                            .monospacedDigit()
                            .foregroundStyle(Theme.scoreOrange)
                        LiveBadge()
                    } else {
                        Text(BerlinTime.time(game.tipOff))
                            .font(Theme.scoreboard(30, weight: .heavy))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                        Text(relativeDay)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                .frame(minWidth: 100)
                team(game.awayClubId, awayName)
            }
            if let venue = context.staticData.venues.first(where: { $0.id == game.venueId }), let name = venue.name {
                Label(name, systemImage: "mappin.and.ellipse")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
        }
        .padding(16)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.status.isLive ? "Live" : "Nächstes Spiel"): \(homeName) gegen \(awayName), \(GamePresentation.statusText(game)), \(BerlinTime.longDay(game.tipOff))")
    }

    private var relativeDay: String {
        let calendar = BerlinTime.calendar
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: Date()), to: calendar.startOfDay(for: game.tipOff)).day ?? 0
        switch days {
        case ..<1: return "Heute"
        case 1: return "Morgen"
        default: return "\(BerlinTime.shortDay(game.tipOff)) · in \(days) Tagen"
        }
    }

    private func team(_ clubId: String, _ name: String) -> some View {
        VStack(spacing: 6) {
            ClubLogo(club: context.staticData.club(clubId), fallbackName: name, size: 52)
                .padding(5)
                .background(Circle().fill(.white.opacity(0.08)))
            Text(name)
                .font(.caption.weight(.bold).width(.condensed))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    MyGamesView()
        .previewEnvironment()
}

#Preview("Ohne Favoriten") {
    MyGamesView()
        .previewEnvironment()
        .environment(\.appContext, AppContext(staticData: PreviewData.staticData, preferences: UserPreferences()))
}
