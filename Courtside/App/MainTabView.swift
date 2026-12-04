import SwiftUI
import CourtsideCore

struct MainTabView: View {
    @Environment(GameRepository.self) private var repository
    @Environment(AreaAlertService.self) private var areaAlert
    @State private var router = DeepLinkRouter.shared
    @Environment(\.appContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var live = LiveUpdater()
    @State private var news = NewsStore()

    var body: some View {
        TabView {
            MyGamesView()
                .tabItem { Label("Meine Spiele", systemImage: "basketball.fill") }
            NewsView()
                .tabItem { Label("News", systemImage: "newspaper.fill") }
            LeaguesView()
                .tabItem { Label("Ligen", systemImage: "trophy.fill") }
            NearbyView()
                .tabItem { Label("In der Nähe", systemImage: "mappin.and.ellipse") }
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape.fill") }
        }
        .environment(live)
        .environment(news)
        .onAppear {
            repository.apply(preferences: context.preferences)
            areaAlert.apply(preferences: context.preferences)
            updateWidgetAndActivities()
        }
        .onChange(of: context.preferences) { _, preferences in
            repository.apply(preferences: preferences)
            areaAlert.apply(preferences: preferences)
            updateWidgetAndActivities()
        }
        // Every successful load (including each live poll) updates widget and Live Activities.
        .onChange(of: repository.lastSuccess) { _, _ in
            updateWidgetAndActivities()
        }
        .onOpenURL { url in
            // courtside://game/<id> from the widget
            guard url.scheme == "courtside", url.host == "game", let id = url.pathComponents.dropFirst().first else { return }
            router.open(gameId: id)
        }
        .sheet(item: $router.pendingGame) { link in
            NavigationStack {
                GameDetailView(gameId: link.id)
                    .appRoutes()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Fertig") { router.pendingGame = nil }
                        }
                    }
            }
        }
        // Live polling only while the app is in the foreground.
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            await live.run(repository: repository)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                BackgroundScheduler.schedule(
                    [repository.nextBackgroundRefreshDate(), areaAlert.nextBackgroundCheckDate()],
                    repository: repository
                )
            } else if phase == .active {
                areaAlert.refreshLocationInForeground()
            }
        }
    }
}

extension MainTabView {
    private func updateWidgetAndActivities() {
        WidgetBridge.update(games: Array(repository.games.values), preferences: context.preferences, data: context.staticData)
        LiveActivityManager.shared.update(with: repository.games)
    }
}

#Preview {
    MainTabView()
        .previewEnvironment()
}
