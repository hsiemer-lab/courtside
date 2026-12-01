import Foundation
import Observation
import CourtsideCore

/// Headlines of the club feeds, loaded at most every 30 minutes per club. Only title,
/// teaser, image link and article link are kept (in memory), never the article itself.
@MainActor
@Observable
final class NewsStore {
    static let refreshInterval: TimeInterval = 30 * 60

    private(set) var items: [NewsItem] = []
    /// Club ID → error of the last load.
    private(set) var failures: [String: String] = [:]
    private(set) var loadingClubIds: Set<String> = []

    @ObservationIgnored private var fetchedAt: [String: Date] = [:]
    @ObservationIgnored private let provider: any NewsProvider

    init(provider: any NewsProvider = FeedNewsProvider()) {
        self.provider = provider
    }

    var isLoading: Bool { !loadingClubIds.isEmpty }

    func items(for clubIds: Set<String>) -> [NewsItem] {
        items.filter { !$0.clubIds.isDisjoint(with: clubIds) }
    }

    func load(_ clubs: [Club], force: Bool = false) async {
        let now = Date()
        let due = clubs.filter { club in
            guard club.newsFeedURL != nil, !loadingClubIds.contains(club.id) else { return false }
            guard !force, let last = fetchedAt[club.id] else { return true }
            return now.timeIntervalSince(last) > Self.refreshInterval
        }
        guard !due.isEmpty else { return }
        let ids = Set(due.map(\.id))
        loadingClubIds.formUnion(ids)
        let result = await provider.news(for: due)
        loadingClubIds.subtract(ids)
        let finished = Date()
        for club in due {
            fetchedAt[club.id] = finished
            failures[club.id] = result.failures[club.id]
        }
        // New items first, so they replace older copies of the same article.
        items = NewsAggregator.merge(result.items + items, now: finished)
    }
}

enum RelativeTime {
    /// e.g. "vor 2 Stunden", "gestern"
    static func text(_ date: Date, now: Date = Date()) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
