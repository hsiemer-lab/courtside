import SwiftUI
import CourtsideCore

struct MainTabView: View {
    var body: some View {
        TabView {
            MyGamesView()
                .tabItem { Label("Meine Spiele", systemImage: "star") }
            NewsView()
                .tabItem { Label("News", systemImage: "newspaper") }
            LeaguesView()
                .tabItem { Label("Ligen", systemImage: "list.number") }
            NearbyView()
                .tabItem { Label("In der Nähe", systemImage: "location") }
            SettingsView()
                .tabItem { Label("Einstellungen", systemImage: "gearshape") }
        }
    }
}

#Preview {
    MainTabView()
        .previewEnvironment()
}
