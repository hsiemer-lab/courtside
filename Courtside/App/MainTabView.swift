import SwiftUI
import CourtsideCore

struct MainTabView: View {
    var body: some View {
        TabView {
            MyGamesView()
                .tabItem { Label("Meine Spiele", systemImage: "star") }
            NearbyView()
                .tabItem { Label("In der Nähe", systemImage: "location") }
            LeaguesView()
                .tabItem { Label("Ligen", systemImage: "list.number") }
            NewsView()
                .tabItem { Label("News", systemImage: "newspaper") }
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape") }
        }
    }
}

#Preview {
    MainTabView()
        .previewEnvironment()
}
