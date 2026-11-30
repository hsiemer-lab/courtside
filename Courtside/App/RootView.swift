import SwiftUI
import SwiftData
import CourtsideCore

/// Shows the onboarding until it has been completed once, then the tab navigation.
struct RootView: View {
    let staticData: StaticData

    @Query private var records: [StoredPreferences]

    var body: some View {
        if let record = records.first, record.hasCompletedOnboarding {
            switch record.loadPreferences() {
            case .success(let preferences):
                MainTabView()
                    .environment(\.appContext, AppContext(staticData: staticData, preferences: preferences))
            case .failure:
                OnboardingView(
                    staticData: staticData,
                    preferences: UserPreferences(),
                    mode: .firstRun,
                    notice: "Deine gespeicherte Auswahl konnte nicht gelesen werden. Bitte wähle Ligen und Clubs erneut."
                )
            }
        } else {
            OnboardingView(staticData: staticData, preferences: UserPreferences(), mode: .firstRun)
        }
    }
}

#Preview("Erster Start") {
    RootView(staticData: PreviewData.staticData)
        .previewEnvironment()
}
