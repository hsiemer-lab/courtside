import Foundation
import SwiftData
import SwiftUI
import CourtsideCore

/// Fictional mock data for SwiftUI previews only. Never used as real master data.
/// Not wrapped in `#if DEBUG`, because `#Preview` blocks are compiled in Release builds too.
@MainActor
enum PreviewData {
    static let season = "2026-2027"

    static let staticData = StaticData(
        season: season,
        leagues: [
            League(id: .bbl, name: "easyCredit BBL", shortName: "BBL", gender: .male, season: season),
            League(id: .proA, name: "BARMER 2. Basketball Bundesliga ProA", shortName: "ProA", gender: .male, season: season),
            League(id: .proB, name: "BARMER 2. Basketball Bundesliga ProB", shortName: "ProB", gender: .male, season: season),
            League(id: .dbbl1, name: "Toyota 1. DBBL", shortName: "DBBL", gender: .female, season: season)
        ],
        clubs: [
            Club(id: "preview-a", name: "Beispielstadt Baskets", league: .bbl, venueId: "preview-venue-a",
                 website: URL(string: "https://example.org"), ticketURL: URL(string: "https://example.org/tickets")),
            Club(id: "preview-b", name: "Musterhausen Riders", league: .bbl, venueId: "preview-venue-b", todo: true),
            Club(id: "preview-e", name: "Probestadt Pirates", league: .bbl, venueId: "preview-venue-b", todo: true),
            Club(id: "preview-f", name: "Testheim Titans", league: .bbl, venueId: "preview-venue-b", todo: true),
            Club(id: "preview-c", name: "Testdorf Towers", league: .proA, venueId: "preview-venue-b", todo: true),
            Club(id: "preview-g", name: "Exempelburg Eagles", league: .proA, venueId: "preview-venue-b", todo: true),
            Club(id: "preview-d", name: "Probeburg Stars", league: .dbbl1, venueId: "preview-venue-a", todo: true),
            Club(id: "preview-h", name: "Musterfeld Queens", league: .dbbl1, venueId: "preview-venue-b", todo: true)
        ],
        venues: [
            Venue(id: "preview-venue-a", name: "Beispielarena", street: "Musterweg 1", postalCode: "12345",
                  city: "Beispielstadt", latitude: 51.25, longitude: 6.39),
            Venue(id: "preview-venue-b", todo: true)
        ]
    )

    static var preferences: UserPreferences {
        UserPreferences(selectedLeagues: [.bbl, .proA], favoriteClubIds: ["preview-a", "preview-c"])
    }

    static var context: AppContext {
        AppContext(staticData: staticData, preferences: preferences)
    }

    static let container: ModelContainer = {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try! ModelContainer(
            for: StoredPreferences.self, CachedGame.self, CachedStandings.self, FetchRecord.self, AreaAlertReport.self,
            configurations: configuration
        )
    }()

    static let repository: GameRepository = {
        let repository = GameRepository(context: container.mainContext, staticData: staticData, demo: true)
        let snapshot = MockGameDataProvider(clubs: staticData.clubs, referenceDate: Date()).snapshot(season: season)
        repository.preload(games: snapshot.games, standings: snapshot.standings, at: Date())
        return repository
    }()

    static let news = NewsStore()

    static let areaAlert = AreaAlertService(repository: repository, staticData: staticData, context: container.mainContext)

    static var sampleGame: Game? {
        repository.games.values.first { $0.status.isLive } ?? repository.games.values.first
    }
}

extension View {
    /// Environment for previews: mock repository, master data, preferences and an in-memory store.
    func previewEnvironment() -> some View {
        self
            .environment(PreviewData.repository)
            .environment(PreviewData.areaAlert)
            .environment(PreviewData.news)
            .environment(\.appContext, PreviewData.context)
            .modelContainer(PreviewData.container)
    }
}
