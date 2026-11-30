import Foundation

/// Sections of the "Meine Spiele" feed.
public struct GameFeed: Equatable, Sendable {
    public var live: [Game] = []
    public var today: [Game] = []
    public var upcoming: [Game] = []
    public var recent: [Game] = []

    public init(live: [Game] = [], today: [Game] = [], upcoming: [Game] = [], recent: [Game] = []) {
        self.live = live
        self.today = today
        self.upcoming = upcoming
        self.recent = recent
    }

    public var isEmpty: Bool { live.isEmpty && today.isEmpty && upcoming.isEmpty && recent.isEmpty }

    /// Builds the feed for the favorite clubs. Days are Berlin days.
    public static func build(
        games: [Game],
        favoriteClubIds: Set<String>,
        now: Date,
        upcomingLimit: Int = 10,
        recentLimit: Int = 10
    ) -> GameFeed {
        let relevant = games.filter { $0.involvesAny(of: favoriteClubIds) }
        let startOfToday = BerlinTime.startOfDay(now)
        let startOfTomorrow = BerlinTime.calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? startOfToday

        var feed = GameFeed()
        feed.live = relevant.filter { $0.status.isLive }.sorted(by: tipOffAscending)
        feed.today = relevant
            .filter { !$0.status.isLive && $0.tipOff >= startOfToday && $0.tipOff < startOfTomorrow }
            .sorted(by: tipOffAscending)
        feed.upcoming = Array(relevant
            .filter { !$0.status.isLive && !$0.status.isOver && $0.tipOff >= startOfTomorrow }
            .sorted(by: tipOffAscending)
            .prefix(upcomingLimit))
        feed.recent = Array(relevant
            .filter { $0.status == .finished && $0.tipOff < startOfToday }
            .sorted { $0.tipOff > $1.tipOff }
            .prefix(recentLimit))
        return feed
    }

    static func tipOffAscending(_ lhs: Game, _ rhs: Game) -> Bool {
        lhs.tipOff == rhs.tipOff ? lhs.id < rhs.id : lhs.tipOff < rhs.tipOff
    }
}

/// Games of one round ("Spieltag").
public struct Matchday: Identifiable, Equatable, Sendable {
    public let round: Int?
    public let games: [Game]

    public var id: Int { round ?? Int.max }

    public var title: String {
        round.map { "\($0). Spieltag" } ?? "Weitere Spiele"
    }

    /// Groups the games of one league by round; games without round come last.
    public static func group(_ games: [Game]) -> [Matchday] {
        let grouped = Dictionary(grouping: games, by: \.round)
        return grouped.keys
            .sorted { ($0 ?? Int.max) < ($1 ?? Int.max) }
            .map { round in
                Matchday(round: round, games: (grouped[round] ?? []).sorted(by: GameFeed.tipOffAscending))
            }
    }

    /// The matchday to show first: the first one that still has games that are not over,
    /// or the last one if the season is finished.
    public static func currentIndex(in matchdays: [Matchday]) -> Int? {
        guard !matchdays.isEmpty else { return nil }
        let numbered = matchdays.indices.filter { matchdays[$0].round != nil }
        let candidates = numbered.isEmpty ? Array(matchdays.indices) : numbered
        return candidates.first { index in
            matchdays[index].games.contains { !$0.status.isOver }
        } ?? candidates.last
    }
}
