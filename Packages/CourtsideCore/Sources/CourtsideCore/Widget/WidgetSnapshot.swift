import Foundation
#if canImport(ActivityKit) && os(iOS)
import ActivityKit
#endif

/// Shared between the app and the widget extension through the App Group container.
public enum SharedContainer {
    public static let appGroup = "group.de.courtside.app"
    public static let snapshotFile = "widget-snapshot.json"
    public static let logoFolder = "logos"
}

/// One game as the widget shows it. Everything is pre-formatted by the app.
public struct WidgetGame: Codable, Sendable, Hashable, Identifiable {
    public let id: String
    public let leagueShortName: String
    public let homeName: String
    public let awayName: String
    public let homeShortName: String
    public let awayShortName: String
    /// File names of the logos in the App Group's logo folder.
    public let homeLogo: String?
    public let awayLogo: String?
    public let homeColorHex: String?
    public let tipOff: Date
    public let isLive: Bool
    public let isFinished: Bool
    public let statusText: String
    public let homeScore: Int?
    public let awayScore: Int?
    public let venueName: String?

    public init(
        id: String, leagueShortName: String, homeName: String, awayName: String, homeShortName: String,
        awayShortName: String, homeLogo: String?, awayLogo: String?, homeColorHex: String?, tipOff: Date,
        isLive: Bool, isFinished: Bool, statusText: String, homeScore: Int?, awayScore: Int?, venueName: String?
    ) {
        self.id = id
        self.leagueShortName = leagueShortName
        self.homeName = homeName
        self.awayName = awayName
        self.homeShortName = homeShortName
        self.awayShortName = awayShortName
        self.homeLogo = homeLogo
        self.awayLogo = awayLogo
        self.homeColorHex = homeColorHex
        self.tipOff = tipOff
        self.isLive = isLive
        self.isFinished = isFinished
        self.statusText = statusText
        self.homeScore = homeScore
        self.awayScore = awayScore
        self.venueName = venueName
    }

    public init(game: Game, data: StaticData) {
        let home = data.club(game.homeClubId)
        let away = data.club(game.awayClubId)
        let venueName: String?
        if case .clubVenue(let venue) = GameVenue.resolve(game, in: data) { venueName = venue.name } else { venueName = game.providerVenueName }
        self.init(
            id: game.id,
            leagueShortName: data.league(game.league)?.shortName ?? "",
            homeName: home?.name ?? game.homeTeamName,
            awayName: away?.name ?? game.awayTeamName,
            homeShortName: home?.shortName ?? WidgetGame.shortName(home?.name ?? game.homeTeamName),
            awayShortName: away?.shortName ?? WidgetGame.shortName(away?.name ?? game.awayTeamName),
            homeLogo: home?.logoAsset.map { "\($0).png" },
            awayLogo: away?.logoAsset.map { "\($0).png" },
            homeColorHex: home?.primaryColorHex,
            tipOff: game.tipOff,
            isLive: game.status.isLive,
            isFinished: game.status == .finished,
            statusText: GamePresentation.statusText(game),
            homeScore: game.homeScore,
            awayScore: game.awayScore,
            venueName: venueName
        )
    }

    /// Compact team name for small widgets: the most distinctive word, e.g.
    /// "ratiopharm ulm" → "ulm", "Veolia Towers Hamburg" → "Hamburg".
    public static func shortName(_ name: String) -> String {
        let words = name.split(separator: " ").map(String.init)
        guard words.count > 1 else { return name }
        let generic: Set<String> = ["baskets", "basketball", "bc", "women", "towers", "riesen", "stars", "lions", "dragons", "knights", "royals"]
        let candidates = words.filter { $0.count > 3 && !generic.contains($0.lowercased()) && $0.first?.isUppercase == true }
        return candidates.last ?? words.last ?? name
    }
}

/// What the widget shows: a featured game (live or next) and a short list.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public let generatedAt: Date
    public let games: [WidgetGame]
    public let hasFavorites: Bool

    public init(generatedAt: Date, games: [WidgetGame], hasFavorites: Bool) {
        self.generatedAt = generatedAt
        self.games = games
        self.hasFavorites = hasFavorites
    }

    public static let empty = WidgetSnapshot(generatedAt: .distantPast, games: [], hasFavorites: false)

    /// Live games of the favorites first, then the next games, then — if nothing is upcoming —
    /// the latest result. At most `limit` games.
    public static func make(games: [Game], favoriteClubIds: Set<String>, data: StaticData, now: Date, limit: Int = 3) -> WidgetSnapshot {
        let feed = GameFeed.build(games: games, favoriteClubIds: favoriteClubIds, now: now, upcomingLimit: limit, recentLimit: 1)
        var selected = feed.live
        selected += feed.today.filter { !$0.status.isLive && !$0.status.isOver }
        selected += feed.upcoming
        if selected.isEmpty {
            selected += feed.today.filter { $0.status == .finished } + feed.recent
        }
        var seen: Set<String> = []
        let unique = selected.filter { seen.insert($0.id).inserted }
        return WidgetSnapshot(
            generatedAt: now,
            games: unique.prefix(limit).map { WidgetGame(game: $0, data: data) },
            hasFavorites: !favoriteClubIds.isEmpty
        )
    }

    /// The widget should refresh at the next tip-off (status changes to live) or in 30 minutes.
    public func nextRefresh(after now: Date) -> Date {
        let nextTipOff = games.filter { !$0.isLive && !$0.isFinished && $0.tipOff > now }.map(\.tipOff).min()
        let soon = now.addingTimeInterval(30 * 60)
        return min(nextTipOff ?? soon, soon)
    }
}

#if canImport(ActivityKit) && os(iOS)
/// Live Activity of one game (lock screen and Dynamic Island).
public struct GameActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var homeScore: Int
        public var awayScore: Int
        public var statusText: String
        public var isLive: Bool
        public var isFinished: Bool

        public init(homeScore: Int, awayScore: Int, statusText: String, isLive: Bool, isFinished: Bool) {
            self.homeScore = homeScore
            self.awayScore = awayScore
            self.statusText = statusText
            self.isLive = isLive
            self.isFinished = isFinished
        }

        public init(game: Game) {
            self.init(
                homeScore: game.homeScore ?? 0, awayScore: game.awayScore ?? 0,
                statusText: GamePresentation.statusText(game), isLive: game.status.isLive,
                isFinished: game.status.isOver
            )
        }
    }

    public let gameId: String
    public let leagueShortName: String
    public let homeName: String
    public let awayName: String
    public let homeShortName: String
    public let awayShortName: String
    public let homeLogo: String?
    public let awayLogo: String?
    public let homeColorHex: String?
    public let tipOff: Date

    public init(game: WidgetGame) {
        gameId = game.id
        leagueShortName = game.leagueShortName
        homeName = game.homeName
        awayName = game.awayName
        homeShortName = game.homeShortName
        awayShortName = game.awayShortName
        homeLogo = game.homeLogo
        awayLogo = game.awayLogo
        homeColorHex = game.homeColorHex
        tipOff = game.tipOff
    }
}
#endif
