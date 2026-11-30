import SwiftUI
import CourtsideCore

struct SettingsView: View {
    let staticData: StaticData
    let preferences: UserPreferences

    @State private var isEditingSelection = false

    private var selectedLeaguesText: String {
        let names = staticData.orderedLeagues
            .filter { preferences.selectedLeagues.contains($0.id) }
            .map(\.shortName)
        return names.isEmpty ? "keine" : names.joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meine Auswahl") {
                    LabeledContent("Ligen", value: selectedLeaguesText)
                    LabeledContent("Favoriten", value: "\(preferences.favoriteClubIds.count)")
                    Button("Ligen und Clubs ändern") { isEditingSelection = true }
                }

                Section {
                    LabeledContent("Saison", value: staticData.season)
                    LabeledContent("Clubs", value: "\(staticData.clubs.count)")
                    LabeledContent("Offene Einträge", value: "\(staticData.openTodoCount)")
                } header: {
                    Text("Stammdaten")
                } footer: {
                    Text("Offene Einträge sind Clubs und Hallen, deren Angaben noch ergänzt oder geprüft werden müssen. Fehlende Angaben blendet die App aus.")
                }

                Section("Datenquellen") {
                    Text("Clubs und Hallen: eigene Stammdaten-Datei. Spieldaten: API-Basketball (ab Phase 2). News: Feeds der Clubs und Ligen (ab Phase 5).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Einstellungen")
            .sheet(isPresented: $isEditingSelection) {
                OnboardingView(staticData: staticData, preferences: preferences, mode: .edit)
            }
        }
    }
}

#Preview {
    SettingsView(staticData: PreviewData.staticData, preferences: PreviewData.preferences)
        .modelContainer(for: StoredPreferences.self, inMemory: true)
}
