import SwiftUI
import SwiftData
import UserNotifications
import CourtsideCore

@main
struct CourtsideApp: App {
    @State private var bootstrap = AppBootstrap.start()

    init() {
        Theme.applyNavigationBarAppearance()
        UNUserNotificationCenter.current().delegate = NotificationPresenter.shared
    }

    private var repository: GameRepository? {
        if case .ready(_, _, let repository) = bootstrap { return repository }
        return nil
    }

    var body: some Scene {
        WindowGroup {
            switch bootstrap {
            case .ready(let container, let staticData, let repository):
                RootView(staticData: staticData)
                    .environment(repository)
                    .modelContainer(container)
            case .failed(let message):
                ContentUnavailableView(
                    "Courtside kann nicht starten",
                    systemImage: "exclamationmark.triangle",
                    description: Text(message)
                )
            }
        }
        .backgroundTask(.appRefresh(GameRepository.backgroundTaskIdentifier)) { [repository] in
            await repository?.backgroundRefresh()
        }
    }
}

@MainActor
enum AppBootstrap {
    enum State {
        case ready(ModelContainer, StaticData, GameRepository)
        case failed(String)
    }

    nonisolated static let demoDefaultsKey = "useDemoData"

    static func start() -> State {
        let staticData: StaticData
        switch BundleStaticData.load() {
        case .success(let data):
            staticData = data
        case .failure(let error):
            return .failed(error.localizedDescription)
        }

        let container: ModelContainer
        do {
            container = try ModelContainer(
                for: StoredPreferences.self, CachedGame.self, CachedStandings.self, FetchRecord.self
            )
        } catch {
            return .failed("Der lokale Speicher konnte nicht geöffnet werden. (\(error.localizedDescription))")
        }

        #if DEBUG
        let demo = UserDefaults.standard.bool(forKey: demoDefaultsKey)
        #else
        let demo = false
        #endif
        let repository = GameRepository(context: container.mainContext, staticData: staticData, demo: demo)
        repository.loadCache()
        return .ready(container, staticData, repository)
    }
}
