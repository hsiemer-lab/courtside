import SwiftUI
import SwiftData
import CoreLocation
import CourtsideCore

/// Card on top of "Meine Spiele" while a game near the user is still to come today.
struct AreaAlertCard: View {
    @Environment(AreaAlertService.self) private var areaAlert
    @Environment(\.appContext) private var context
    @Environment(\.openURL) private var openURL

    var body: some View {
        let matches = areaAlert.cardMatches()
        if !matches.isEmpty {
            Section {
                ForEach(matches.prefix(3)) { match in
                    VStack(alignment: .leading, spacing: 6) {
                        NavigationLink(value: Route.game(match.game.id)) {
                            GameRow(game: match.game, showsDate: false, showsLeague: true)
                        }
                        HStack {
                            Label("\(NearbyFinder.distanceText(match.distanceKm)) · \(match.venue.name ?? "Halle")", systemImage: "mappin.and.ellipse")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            Spacer()
                            if let url = GamePresentation.ticketLink(for: context.staticData.club(match.game.homeClubId)) {
                                Button("Tickets") { openURL(url) }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                            }
                        }
                    }
                }
                if matches.count > 3 {
                    Text("… und \(matches.count - 3) weitere Spiele heute in deiner Nähe")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } header: {
                SectionTitle(title: "Heute in deiner Nähe", systemImage: "location.fill", color: .orange)
            }
        }
    }
}

/// Settings → Area-Alarm.
struct AreaAlertSettingsView: View {
    @Environment(AreaAlertService.self) private var areaAlert
    @Environment(\.appContext) private var context
    @Environment(\.modelContext) private var modelContext
    @State private var draft = AreaAlertSettings()
    @State private var didLoad = false
    @State private var isExplainingPermission = false
    @State private var saveError: String?
    @State private var isChecking = false

    var body: some View {
        Form {
            Section {
                Toggle("Area-Alarm", isOn: $draft.isEnabled)
            } footer: {
                Text("Meldet dir, wenn heute ein Spiel in deiner Nähe stattfindet – zum Beispiel auf Reisen. Eine Mitteilung pro Spiel und Tag, mit Tickets, Route und Details.")
            }

            if draft.isEnabled {
                Section {
                    permissionRow
                } header: {
                    Text("Standort")
                }

                Section {
                    ForEach(context.staticData.orderedLeagues) { league in
                        Button {
                            if draft.leagues.contains(league.id) {
                                draft.leagues.remove(league.id)
                            } else {
                                draft.leagues.insert(league.id)
                            }
                        } label: {
                            HStack {
                                LeagueLogo(league: league, size: 28)
                                Text(league.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if draft.leagues.contains(league.id) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                        .accessibilityAddTraits(draft.leagues.contains(league.id) ? .isSelected : [])
                    }
                    Toggle("Favoriten immer melden", isOn: $draft.includeFavoritesAlways)
                } header: {
                    Text("Was meldet")
                } footer: {
                    Text("Jedes Spiel der markierten Ligen im Umkreis. Deine Lieblingsclubs auf Wunsch in jeder Liga.")
                }

                Section {
                    Picker("Umkreis", selection: $draft.radiusKm) {
                        ForEach(AreaAlertPlanner.radiusOptions, id: \.self) { Text("\($0) km").tag($0) }
                    }
                    Picker("Täglicher Hinweis ab", selection: $draft.notifyHour) {
                        ForEach(6...21, id: \.self) { Text("\($0):00 Uhr").tag($0) }
                    }
                } footer: {
                    Text("Den täglichen Check führt iOS im Hintergrund aus, sobald das System es erlaubt – meist kurz nach der gewählten Uhrzeit. Bei einem Ortswechsel von einigen Kilometern prüft die App sofort. Gemeldet werden Spiele, die frühestens in einer Stunde beginnen.")
                }

                Section {
                    LabeledContent("Hintergrund-Überwachung", value: areaAlert.isMonitoring ? "aktiv" : "aus")
                    LabeledContent("Letzter Standort", value: areaAlert.lastLocation == nil ? "unbekannt" : "bekannt")
                    if let lastCheck = areaAlert.lastCheck {
                        LabeledContent("Letzte Prüfung", value: "\(BerlinTime.time(lastCheck)) Uhr")
                    }
                    if let result = areaAlert.lastResult {
                        Text(result)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        isChecking = true
                        Task {
                            await areaAlert.check(trigger: "Manuell")
                            isChecking = false
                        }
                    } label: {
                        if isChecking {
                            ProgressView()
                        } else {
                            Text("Jetzt prüfen")
                        }
                    }
                    .disabled(isChecking)
                    #if DEBUG
                    Button("Heutige Meldungen zurücksetzen (Test)", role: .destructive) {
                        areaAlert.resetReports()
                    }
                    #endif
                } header: {
                    Text("Status")
                }
            }

            if let saveError {
                Section {
                    Text(saveError).foregroundStyle(.orange)
                }
            }
        }
        .navigationTitle("Area-Alarm")
        .onAppear {
            guard !didLoad else { return }
            draft = context.preferences.areaAlert
            didLoad = true
        }
        .onChange(of: draft) { old, new in
            guard didLoad, old != new else { return }
            if new.isEnabled && !old.isEnabled {
                isExplainingPermission = !areaAlert.hasAlwaysPermission
                Task { _ = await NotificationService.requestAuthorization() }
            }
            save(new)
        }
        .sheet(isPresented: $isExplainingPermission) {
            AlwaysPermissionExplainer {
                areaAlert.requestAlwaysPermission()
                isExplainingPermission = false
            } onSkip: {
                isExplainingPermission = false
            }
        }
    }

    @ViewBuilder
    private var permissionRow: some View {
        switch areaAlert.authorization {
        case .authorizedAlways:
            Label("„Immer“ erlaubt – Mitteilungen auch im Hintergrund", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .authorizedWhenInUse:
            VStack(alignment: .leading, spacing: 8) {
                Label("Nur „Beim Verwenden“ – Hinweis als Karte in „Meine Spiele“, keine Mitteilung", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.orange)
                Button("„Immer“ erlauben") { isExplainingPermission = true }
            }
        case .denied, .restricted:
            Label("Standort nicht erlaubt. Bitte in den iOS-Einstellungen unter Courtside ändern.", systemImage: "xmark.circle")
                .foregroundStyle(.red)
        default:
            Button("Standort erlauben") { isExplainingPermission = true }
        }
    }

    private func save(_ settings: AreaAlertSettings) {
        var preferences = context.preferences
        preferences.areaAlert = settings
        do {
            try PreferencesStore.save(preferences, in: modelContext)
            saveError = nil
        } catch {
            saveError = "Die Einstellung konnte nicht gespeichert werden. (\(error.localizedDescription))"
        }
    }
}

/// Explains why the area alert needs "Always" location access.
private struct AlwaysPermissionExplainer: View {
    let onAllow: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "location.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("Standort „Immer“")
                .font(Theme.scoreboard(28, weight: .black))
            Text("Damit Courtside dich auch bei geschlossener App auf Spiele in deiner Nähe hinweisen kann, braucht der Area-Alarm den Standort „Immer“. Die App nutzt dafür nur die stromsparende Erkennung größerer Ortswechsel (einige Kilometer) – keine laufende Ortung.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Text("Ohne „Immer“ funktioniert der Alarm nur, wenn du die App öffnest: als Karte oben in „Meine Spiele“.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("„Immer“ erlauben", action: onAllow)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            Button("Nur in der App", action: onSkip)
        }
        .padding(28)
        .presentationDetents([.large])
    }
}

#Preview {
    NavigationStack {
        AreaAlertSettingsView()
    }
    .previewEnvironment()
}
