import SwiftUI
import SwiftData
import CourtsideCore

struct SettingsView: View {
    @Environment(GameRepository.self) private var repository
    @Environment(LiveUpdater.self) private var live
    @Environment(\.appContext) private var context
    @Environment(\.modelContext) private var modelContext
    @State private var isEditingSelection = false
    @State private var notificationMessage: String?
    @State private var notifyOnTipOff = false
    @State private var notifyOnFinal = false
    #if DEBUG
    @AppStorage(AppBootstrap.demoDefaultsKey) private var useDemoData = false
    #endif

    private var selectedLeaguesText: String {
        let names = context.staticData.orderedLeagues
            .filter { context.preferences.selectedLeagues.contains($0.id) }
            .map(\.shortName)
        return names.isEmpty ? "keine" : names.joined(separator: ", ")
    }

    private var liveStatus: String {
        guard live.isActive else { return "pausiert – kein Spiel läuft" }
        let leagues = context.staticData.orderedLeagues.filter { live.activeLeagues.contains($0.id) }.map(\.shortName)
        let errors = live.consecutiveErrors > 0 ? ", \(live.consecutiveErrors) Fehler in Folge" : ""
        return "aktiv (\(leagues.joined(separator: ", "))\(errors))"
    }

    /// Asks for permission when a switch is turned on, then saves both switches.
    private func saveNotificationSwitches(turnedOn: Bool) async {
        if turnedOn {
            let granted = await NotificationService.requestAuthorization()
            guard granted else {
                notificationMessage = "Mitteilungen sind für Courtside nicht erlaubt. Du kannst das in den iOS-Einstellungen ändern."
                notifyOnTipOff = context.preferences.notifyOnTipOff
                notifyOnFinal = context.preferences.notifyOnFinal
                return
            }
        }
        notificationMessage = nil
        var preferences = context.preferences
        preferences.notifyOnTipOff = notifyOnTipOff
        preferences.notifyOnFinal = notifyOnFinal
        do {
            try PreferencesStore.save(preferences, in: modelContext)
        } catch {
            notificationMessage = "Die Einstellung konnte nicht gespeichert werden. (\(error.localizedDescription))"
        }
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
                    NavigationLink {
                        AreaAlertSettingsView()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "location.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Area-Alarm")
                                    .font(.headline)
                                Text("Heute in deiner Nähe: Spiele im Umkreis melden")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(context.preferences.areaAlert.isEnabled ? "an" : "aus")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    Toggle("Spielbeginn meiner Clubs", isOn: $notifyOnTipOff)
                    Toggle("Endergebnis meiner Clubs", isOn: $notifyOnFinal)
                    if let notificationMessage {
                        Text(notificationMessage)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                } header: {
                    Text("Benachrichtigungen")
                } footer: {
                    Text("Spielbeginn kommt zuverlässig zur Anwurfzeit. Endergebnisse holt iOS im Hintergrund ab, wann es das System erlaubt – sie können sich ohne eigenen Server deutlich verspäten.")
                }

                Section {
                    LabeledContent("Status", value: liveStatus)
                    if let next = live.nextPoll {
                        LabeledContent("Nächste Abfrage", value: "\(BerlinTime.time(next)):\(String(format: "%02d", Calendar.current.component(.second, from: next))) Uhr")
                    }
                    LabeledContent("Live-Abfragen seit App-Start", value: "\(live.requestCount)")
                } header: {
                    Text("Live")
                } footer: {
                    Text("Live-Stände werden nur abgefragt, solange die App offen ist und ein Spiel läuft oder in den nächsten 15 Minuten beginnt – alle 30 Sekunden, bei Fehlern seltener. Sonst erfolgt keine Abfrage.")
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
                    Text("Spieldaten: API-Basketball (api-sports.io). Clubs, Hallen und Links: eigene Stammdaten. Karten: Apple Karten. Basketball-Plätze: Apple Karten und eigene Ortsliste. Vereins- und Ligamarken gehören ihren Inhabern.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Einstellungen")
            .onAppear {
                notifyOnTipOff = context.preferences.notifyOnTipOff
                notifyOnFinal = context.preferences.notifyOnFinal
            }
            .onChange(of: notifyOnTipOff) { _, enabled in
                guard enabled != context.preferences.notifyOnTipOff else { return }
                Task { await saveNotificationSwitches(turnedOn: enabled) }
            }
            .onChange(of: notifyOnFinal) { _, enabled in
                guard enabled != context.preferences.notifyOnFinal else { return }
                Task { await saveNotificationSwitches(turnedOn: enabled) }
            }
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
        .environment(LiveUpdater())
        .previewEnvironment()
}
