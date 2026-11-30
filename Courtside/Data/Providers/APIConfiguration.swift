import Foundation
import CourtsideCore

/// Reads API keys that `Secrets.xcconfig` injects into the Info.plist at build time.
enum APIConfiguration {
    static let apiBasketballInfoKey = "APIBasketballKey"

    static var apiBasketballKey: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: apiBasketballInfoKey) as? String else { return nil }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // Without Secrets.xcconfig the build setting expands to an empty string; also guard
        // against a literal "$(...)" left in the Info.plist.
        return key.isEmpty || key.hasPrefix("$(") ? nil : key
    }

    /// Provider per league. All leagues use API-Basketball for now (see docs/data-sources.md);
    /// ProB returns no games until the provider adds the 2026-27 season.
    static func makeProvider(staticData: StaticData, demo: Bool) -> any GameDataProvider & PlayerDataProvider {
        if demo {
            return MockGameDataProvider(clubs: staticData.clubs, referenceDate: Date())
        }
        let apiBasketball = APIBasketballProvider(apiKey: apiBasketballKey ?? "", clubs: staticData.clubs)
        return RoutedGameDataProvider([
            .init(provider: apiBasketball, leagues: Set(LeagueID.allCases))
        ])
    }
}
