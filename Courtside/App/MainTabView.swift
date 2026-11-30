import SwiftUI
import CourtsideCore

struct MainTabView: View {
    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @State private var live = LiveUpdater()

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
        .onAppear { repository.apply(preferences: context.preferences) }
        .onChange(of: context.preferences) { _, preferences in
            repository.apply(preferences: preferences)
        }
        // Live polling only while the app is in the foreground.
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            await live.run(repository: repository)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                repository.scheduleBackgroundRefresh()
            }
        }
    }
}

#Preview {
    MainTabView()
        .previewEnvironment()
}
