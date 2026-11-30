import SwiftUI
import SwiftData
import CourtsideCore

/// Shows the onboarding until it has been completed once, then the tab navigation.
struct RootView: View {
    let staticData: Result<StaticData, StaticDataLoadError>

    @Query private var records: [StoredPreferences]

    var body: some View {
        switch staticData {
        case .failure(let error):
            ContentUnavailableView(
                "Stammdaten fehlen",
                systemImage: "exclamationmark.triangle",
                description: Text(error.localizedDescription)
            )
        case .success(let data):
            content(for: data)
        }
    }

    @ViewBuilder
    private func content(for data: StaticData) -> some View {
        if let record = records.first, record.hasCompletedOnboarding {
            switch record.loadPreferences() {
            case .success(let preferences):
                MainTabView(staticData: data, preferences: preferences)
            case .failure:
                OnboardingView(
                    staticData: data,
                    preferences: UserPreferences(),
                    mode: .firstRun,
                    notice: "Deine gespeicherte Auswahl konnte nicht gelesen werden. Bitte wähle Ligen und Clubs erneut."
                )
            }
        } else {
            OnboardingView(staticData: data, preferences: UserPreferences(), mode: .firstRun)
        }
    }
}

#Preview("Erster Start") {
    RootView(staticData: .success(PreviewData.staticData))
        .modelContainer(for: StoredPreferences.self, inMemory: true)
}

#Preview("Stammdaten fehlen") {
    RootView(staticData: .failure(.missingFile))
        .modelContainer(for: StoredPreferences.self, inMemory: true)
}
