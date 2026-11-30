import SwiftUI
import SwiftData
import CourtsideCore

@main
struct CourtsideApp: App {
    private let staticData = BundleStaticData.load()

    var body: some Scene {
        WindowGroup {
            RootView(staticData: staticData)
        }
        .modelContainer(for: StoredPreferences.self)
    }
}
