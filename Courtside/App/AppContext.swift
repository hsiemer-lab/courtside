import SwiftUI
import CourtsideCore

/// Master data and the user's selection, available to every screen via the environment.
struct AppContext: Sendable {
    var staticData: StaticData
    var preferences: UserPreferences

    func isFavorite(_ clubId: String) -> Bool {
        preferences.favoriteClubIds.contains(clubId)
    }

    /// Leagues of the favorite clubs.
    var favoriteLeagues: Set<LeagueID> {
        Set(staticData.clubs.filter { preferences.favoriteClubIds.contains($0.id) }.map(\.league))
    }

    func teamName(_ clubId: String, fallback: String) -> String {
        GamePresentation.teamName(clubId: clubId, fallback: fallback, in: staticData)
    }
}

private struct AppContextKey: EnvironmentKey {
    static let defaultValue = AppContext(
        staticData: StaticData(season: "", leagues: [], clubs: [], venues: []),
        preferences: UserPreferences()
    )
}

extension EnvironmentValues {
    var appContext: AppContext {
        get { self[AppContextKey.self] }
        set { self[AppContextKey.self] = newValue }
    }
}

/// Navigation targets shared by all tabs.
enum Route: Hashable {
    case game(String)
    case club(String)
    case league(LeagueID)
}

private struct RouteDestination: View {
    let route: Route

    var body: some View {
        switch route {
        case .game(let id):
            GameDetailView(gameId: id)
        case .club(let id):
            ClubView(clubId: id)
        case .league(let league):
            LeagueDetailView(leagueId: league)
        }
    }
}

extension View {
    func appRoutes() -> some View {
        navigationDestination(for: Route.self) { RouteDestination(route: $0) }
    }
}
