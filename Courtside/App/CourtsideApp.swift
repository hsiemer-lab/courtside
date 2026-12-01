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
        NotificationService.registerCategories()
    }

    private var repository: GameRepository? {
        if case .ready(_, _, let repository, _) = bootstrap { return repository }
        return nil
    }

    private var areaAlert: AreaAlertService? {
        if case .ready(_, _, _, let areaAlert) = bootstrap { return areaAlert }
        return nil
    }

    var body: some Scene {
        WindowGroup {
            switch bootstrap {
            case .ready(let container, let staticData, let repository, let areaAlert):
                RootView(staticData: staticData)
                    .environment(repository)
                    .environment(areaAlert)
                    .modelContainer(container)
            case .failed(let message):
                ContentUnavailableView(
                    "Courtside kann nicht starten",
                    systemImage: "exclamationmark.triangle",
                    description: Text(message)
                )
            }
        }
        .backgroundTask(.appRefresh(GameRepository.backgroundTaskIdentifier)) { [repository, areaAlert] in
            await Self.runBackgroundTask(repository: repository, areaAlert: areaAlert)
        }
    }
}

extension CourtsideApp {
    /// Background app refresh: final results, daily area check, then the next request.
    @MainActor
    static func runBackgroundTask(repository: GameRepository?, areaAlert: AreaAlertService?) async {
        guard let repository else { return }
        await repository.backgroundRefresh()
        await areaAlert?.dailyCheckIfDue()
        BackgroundScheduler.schedule(
            [repository.nextBackgroundRefreshDate(), areaAlert?.nextBackgroundCheckDate()],
            repository: repository
        )
    }
}

@MainActor
enum AppBootstrap {
    enum State {
        case ready(ModelContainer, StaticData, GameRepository, AreaAlertService)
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
                for: StoredPreferences.self, CachedGame.self, CachedStandings.self, FetchRecord.self, AreaAlertReport.self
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
        // Created at launch so that iOS can deliver significant location changes after a relaunch.
        let areaAlert = AreaAlertService(repository: repository, staticData: staticData, context: container.mainContext)
        return .ready(container, staticData, repository, areaAlert)
    }
}
