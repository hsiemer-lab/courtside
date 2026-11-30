import SwiftUI
import CourtsideCore

struct SettingsView: View {
    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @State private var isEditingSelection = false
    #if DEBUG
    @AppStorage(AppBootstrap.demoDefaultsKey) private var useDemoData = false
    #endif

    private var selectedLeaguesText: String {
        let names = context.staticData.orderedLeagues
            .filter { context.preferences.selectedLeagues.contains($0.id) }
            .map(\.shortName)
        return names.isEmpty ? "keine" : names.joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Meine Auswahl") {
                    LabeledContent("Ligen", value: selectedLeaguesText)
                    LabeledContent("Favoriten", value: "\(context.preferences.favoriteClubIds.count)")
                    Button("Ligen und Clubs ändern") { isEditingSelection = true }
                }

                Section {
                    LabeledContent("Anbieter", value: repository.isDemo ? "Demo-Daten" : "API-Basketball")
                    LabeledContent("API-Key", value: repository.hasAPIKey ? "hinterlegt" : "fehlt")
                    LabeledContent(
                        "Letzter Abruf",
                        value: repository.lastSuccess.map { "\(BerlinTime.dateTime($0)) Uhr" } ?? "noch keiner"
                    )
                    if let message = repository.errorMessage {
                        LabeledContent("Letzter Fehler") {
                            Text(message)
                                .foregroundStyle(.orange)
                        }
                    }
                    NavigationLink("Abrufprotokoll") { FetchLogView() }
                    #if DEBUG
                    Toggle("Demo-Daten verwenden", isOn: $useDemoData)
                    #endif
                } header: {
                    Text("Datenquelle")
                } footer: {
                    Text("Spielpläne werden höchstens alle 12 Stunden neu geladen, Ergebnisse beendeter Spiele nicht erneut abgerufen. Den API-Key trägst du in Secrets.xcconfig ein.")
                }

                Section {
                    LabeledContent("Saison", value: context.staticData.season)
                    LabeledContent("Clubs", value: "\(context.staticData.clubs.count)")
                    LabeledContent("Offene Einträge", value: "\(context.staticData.openTodoCount)")
                } header: {
                    Text("Stammdaten")
                } footer: {
                    Text("Offene Einträge sind Clubs und Hallen, deren Angaben noch ergänzt oder geprüft werden müssen. Fehlende Angaben blendet die App aus.")
                }

                Section("Hinweis") {
                    Text("Spieldaten: API-Basketball (api-sports.io). Clubs, Hallen und Links: eigene Stammdaten. Karten: Apple Karten. Basketball-Plätze: © OpenStreetMap-Mitwirkende (ODbL). Vereins- und Ligamarken gehören ihren Inhabern.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Einstellungen")
            .sheet(isPresented: $isEditingSelection) {
                OnboardingView(staticData: context.staticData, preferences: context.preferences, mode: .edit)
            }
            #if DEBUG
            .onChange(of: useDemoData) { _, enabled in
                repository.setDemoMode(enabled)
            }
            #endif
        }
    }
}

private struct FetchLogView: View {
    @Environment(GameRepository.self) private var repository

    var body: some View {
        List {
            if repository.log.isEmpty {
                Text("Seit dem App-Start wurde noch nichts abgerufen.")
                    .foregroundStyle(.secondary)
            }
            ForEach(repository.log.reversed()) { entry in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Image(systemName: entry.error == nil ? "checkmark.circle" : "xmark.octagon")
                            .foregroundStyle(entry.error == nil ? AnyShapeStyle(.green) : AnyShapeStyle(.red))
                            .accessibilityLabel(entry.error == nil ? "Erfolgreich" : "Fehler")
                        Text(entry.request)
                        Spacer()
                        Text(BerlinTime.time(entry.date))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    if let error = entry.error {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle("Abrufprotokoll")
    }
}

#Preview {
    SettingsView()
        .previewEnvironment()
}
