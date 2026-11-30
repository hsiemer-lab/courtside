import SwiftUI
import CourtsideCore

/// Feed of the favorite clubs: live, today, next games, last results.
struct MyGamesView: View {
    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context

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
                .appRoutes()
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
                systemImage: "star",
                description: Text("Wähle unter Einstellungen → „Ligen und Clubs ändern“ deine Lieblingsclubs aus.")
            )
        } else {
            let feed = self.feed
            List {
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
                gameSection("Live", feed.live, showsDate: false)
                gameSection("Heute", feed.today, showsDate: false)
                gameSection("Nächste Spiele", feed.upcoming, showsDate: true)
                gameSection("Letzte Ergebnisse", feed.recent, showsDate: true)
                Section {
                    DataStatusView()
                }
            }
            .refreshable {
                await repository.refresh(leagues: context.favoriteLeagues, includeToday: true)
            }
        }
    }

    @ViewBuilder
    private func gameSection(_ title: String, _ games: [Game], showsDate: Bool) -> some View {
        if !games.isEmpty {
            Section(title) {
                ForEach(games) { game in
                    NavigationLink(value: Route.game(game.id)) {
                        GameRow(game: game, showsDate: showsDate, showsLeague: true)
                    }
                }
            }
        }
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
