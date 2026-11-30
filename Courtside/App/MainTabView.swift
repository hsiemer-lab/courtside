import SwiftUI
import CourtsideCore

struct MainTabView: View {
    let staticData: StaticData
    let preferences: UserPreferences

    var body: some View {
        TabView {
            MyGamesView(staticData: staticData, preferences: preferences)
                .tabItem { Label("Meine Spiele", systemImage: "star") }
            NearbyView()
                .tabItem { Label("In der Nähe", systemImage: "location") }
            LeaguesView()
                .tabItem { Label("Ligen", systemImage: "list.number") }
            NewsView()
                .tabItem { Label("News", systemImage: "newspaper") }
            SettingsView(staticData: staticData, preferences: preferences)
                .tabItem { Label("Einstellungen", systemImage: "gearshape") }
        }
    }
}

#Preview {
    MainTabView(staticData: PreviewData.staticData, preferences: PreviewData.preferences)
        .modelContainer(for: StoredPreferences.self, inMemory: true)
}
