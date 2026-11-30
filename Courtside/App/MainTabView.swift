import SwiftUI
import CourtsideCore

struct MainTabView: View {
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
    }
}

#Preview {
    MainTabView()
        .previewEnvironment()
}
