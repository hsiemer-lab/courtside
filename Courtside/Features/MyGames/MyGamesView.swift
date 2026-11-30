import SwiftUI
import CourtsideCore

/// Placeholder until phase 2: shows the saved favorites so the selection can be checked.
struct MyGamesView: View {
    let staticData: StaticData
    let preferences: UserPreferences

    private var favoriteSections: [ClubSection] {
        staticData.orderedLeagues.compactMap { league in
            let clubs = staticData.clubs(in: league.id)
                .filter { preferences.favoriteClubIds.contains($0.id) }
            return clubs.isEmpty ? nil : ClubSection(league: league, clubs: clubs)
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if favoriteSections.isEmpty {
                    ContentUnavailableView(
                        "Keine Favoriten",
                        systemImage: "star",
                        description: Text("Wähle unter Einstellungen deine Lieblingsclubs aus.")
                    )
                } else {
                    List {
                        Section {
                            Label("Spielpläne und Ergebnisse folgen in Phase 2.", systemImage: "info.circle")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(favoriteSections) { section in
                            Section(section.league.name) {
                                ForEach(section.clubs) { club in
                                    Text(club.name)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Meine Spiele")
        }
    }
}

#Preview {
    MyGamesView(staticData: PreviewData.staticData, preferences: PreviewData.preferences)
}

#Preview("Ohne Favoriten") {
    MyGamesView(staticData: PreviewData.staticData, preferences: UserPreferences())
}
