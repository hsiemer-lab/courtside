import Foundation
import Observation
import SwiftData
import BackgroundTasks
import CourtsideCore

struct FetchLogEntry: Identifiable, Sendable {
    let id = UUID()
    let date: Date
    let request: String
    let error: String?
}

/// Single source of game data for all screens: serves cached games immediately and refreshes
/// them from the provider according to `RefreshPlanner`.
@MainActor
@Observable
final class GameRepository {
    enum LoadState: Equatable {
        case idle
        case loading
        case failed(String)
    }

    private(set) var games: [String: Game] = [:]
    private(set) var standings: [LeagueID: [StandingRow]] = [:]
    private(set) var state: LoadState = .idle
    private(set) var lastSuccess: Date?
    private(set) var log: [FetchLogEntry] = []
    private(set) var isDemo: Bool
    private(set) var boxScores: [String: BoxScore] = [:]
    private(set) var rosters: [String: [Player]] = [:]
    private(set) var statsErrors: [String: String] = [:]

    @ObservationIgnored private var provider: any GameDataProvider & PlayerDataProvider
    @ObservationIgnored private var preferences: UserPreferences?
    @ObservationIgnored private var rosterDates: [String: Date] = [:]
    @ObservationIgnored private var notifiedFinals: Set<String> = Set(UserDefaults.standard.stringArray(forKey: "notifiedFinals") ?? [])
    private let context: ModelContext
    private let staticData: StaticData
    @ObservationIgnored private var fetchDates: [String: Date] = [:]
    @ObservationIgnored private var isRefreshing = false

    var season: String { staticData.season }
    var hasAPIKey: Bool { APIConfiguration.apiBasketballKey != nil }

    init(context: ModelContext, staticData: StaticData, demo: Bool) {
        self.context = context
        self.staticData = staticData
        self.isDemo = demo
        self.provider = APIConfiguration.makeProvider(staticData: staticData, demo: demo)
    }

    // MARK: - Queries

    func game(id: String) -> Game? { games[id] }

    func games(in league: LeagueID) -> [Game] {
        games.values.filter { $0.league == league }
    }

    func games(of clubId: String) -> [Game] {
        games.values.filter { $0.involves(clubId) }.sorted { $0.tipOff < $1.tipOff }
    }

    var isLoading: Bool { state == .loading }

    var errorMessage: String? {
        if case .failed(let message) = state { return message }
        return nil
    }

    // MARK: - Demo mode

    func setDemoMode(_ enabled: Bool) {
        guard enabled != isDemo else { return }
        isDemo = enabled
        provider = APIConfiguration.makeProvider(staticData: staticData, demo: enabled)
        games = [:]
        standings = [:]
        boxScores = [:]
        rosters = [:]
        rosterDates = [:]
        statsErrors = [:]
        fetchDates = [:]
        lastSuccess = nil
        state = .idle
        if !enabled {
            loadCache()
        }
    }

    /// Fills the repository without network access (previews).
    func preload(games: [Game], standings: [LeagueID: [StandingRow]], at date: Date) {
        self.games = Dictionary(games.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        self.standings = standings
        lastSuccess = date
        for league in LeagueID.allCases {
            fetchDates[FetchKey.schedule(league, season)] = date
            fetchDates[FetchKey.standings(league, season)] = date
        }
    }

    // MARK: - Cache

    func loadCache() {
        guard !isDemo else { return }
        let season = self.season
        do {
            let cachedGames = try context.fetch(FetchDescriptor<CachedGame>(predicate: #Predicate { $0.season == season }))
            var result: [String: Game] = [:]
            var unreadable = 0
            for item in cachedGames {
                do {
                    let game = try item.decoded()
                    result[game.id] = game
                } catch {
                    unreadable += 1
                }
            }
            games = result
            if unreadable > 0 {
                appendLog("Cache lesen", error: "\(unreadable) gespeicherte Spiele waren nicht lesbar und werden neu geladen.")
            }

            let cachedStandings = try context.fetch(FetchDescriptor<CachedStandings>(predicate: #Predicate { $0.season == season }))
            for item in cachedStandings {
                guard let league = LeagueID(rawValue: item.leagueRaw) else { continue }
                if let rows = try? JSONDecoder().decode([StandingRow].self, from: item.payload) {
                    standings[league] = rows
                }
            }

            let records = try context.fetch(FetchDescriptor<FetchRecord>())
            fetchDates = Dictionary(records.map { ($0.key, $0.date) }, uniquingKeysWith: { first, _ in first })
            lastSuccess = fetchDates[FetchKey.lastSuccess]
        } catch {
            state = .failed("Gespeicherte Spiele konnten nicht geladen werden.")
            appendLog("Cache lesen", error: error.localizedDescription)
        }
    }

    // MARK: - Refresh

    /// Loads what is missing or outdated for the given leagues. `includeToday` additionally
    /// updates today's games (pull to refresh); schedules are still loaded at most every 12 h.
    func refresh(leagues: Set<LeagueID>, includeToday: Bool) async {
        guard !leagues.isEmpty, !isRefreshing else { return }
        let now = Date()
        let plan = RefreshPlanner.plan(
            leagues: leagues,
            lastScheduleFetch: dates { FetchKey.schedule($0, season) },
            lastStandingsFetch: dates { FetchKey.standings($0, season) },
            games: Array(games.values),
            now: now,
            includeToday: includeToday
        )
        guard !plan.isEmpty else { return }

        isRefreshing = true
        state = .loading
        defer { isRefreshing = false }

        var firstError: String?
        let season = self.season
        let provider = self.provider

        for league in plan.schedules {
            let error = await run("Spielplan \(league.rawValue)") {
                let fetched = try await provider.schedule(league: league, season: season)
                try store(fetched)
                setFetchDate(FetchKey.schedule(league, season), now)
            }
            firstError = firstError ?? error
        }
        for day in plan.resultDays {
            let requested = leagues
            let error = await run("Ergebnisse \(BerlinTime.isoDay(day))") {
                let fetched = try await provider.games(on: day, leagues: requested)
                try store(fetched)
            }
            firstError = firstError ?? error
        }
        for league in plan.standings {
            let error = await run("Tabelle \(league.rawValue)") {
                let rows = try await provider.standings(league: league, season: season)
                try storeStandings(rows, league: league, at: now)
                setFetchDate(FetchKey.standings(league, season), now)
            }
            firstError = firstError ?? error
        }

        if let firstError {
            state = .failed(firstError)
        } else {
            state = .idle
            lastSuccess = now
            setFetchDate(FetchKey.lastSuccess, now)
        }
        if !plan.schedules.isEmpty {
            rescheduleTipOffReminders()
        }
        save()
    }

    // MARK: - Live

    /// One request for today's games of the given leagues (live polling). Returns false on error.
    @discardableResult
    func refreshLive(leagues: Set<LeagueID>) async -> Bool {
        guard !leagues.isEmpty, !isRefreshing else { return true }
        let provider = self.provider
        let label = "Live " + LeagueID.allCases.filter { leagues.contains($0) }.map(\.rawValue).joined(separator: ", ")
        let error = await run(label) {
            let fetched = try await provider.games(on: Date(), leagues: leagues)
            try store(fetched)
        }
        if let error {
            state = .failed(error)
        } else {
            if state != .loading { state = .idle }
            lastSuccess = Date()
            setFetchDate(FetchKey.lastSuccess, Date())
        }
        save()
        return error == nil
    }

    // MARK: - Box scores and rosters

    /// Loads the box score of a live or finished game. Finished games are loaded only once.
    func loadBoxScore(for game: Game, force: Bool = false) async {
        guard game.league.hasBoxScores, game.status.isLive || game.status == .finished else { return }
        if !force, game.status == .finished, boxScores[game.id] != nil { return }
        let provider = self.provider
        var result: BoxScore?
        let error = await run("Boxscore \(game.id)") {
            result = try await provider.boxScore(game: game)
        }
        if let result {
            boxScores[game.id] = result
            statsErrors[game.id] = nil
        } else if let error {
            statsErrors[game.id] = error
        }
    }

    /// Loads the roster of a club at most once a day.
    func loadRoster(for club: Club) async {
        guard club.league.hasRosters else { return }
        if let date = rosterDates[club.id], Date().timeIntervalSince(date) < 24 * 60 * 60 { return }
        let provider = self.provider
        let season = self.season
        var players: [Player]?
        let error = await run("Kader \(club.id)") {
            players = try await provider.roster(league: club.league, clubId: club.id, season: season)
        }
        if let players {
            rosters[club.id] = players
            rosterDates[club.id] = Date()
            statsErrors[club.id] = nil
        } else if let error {
            statsErrors[club.id] = error
        }
    }

    // MARK: - Notifications and background refresh

    nonisolated static let backgroundTaskIdentifier = "de.courtside.app.refresh"

    /// Called whenever the saved preferences change.
    func apply(preferences: UserPreferences) {
        let old = self.preferences
        self.preferences = preferences
        if old?.notifyOnTipOff != preferences.notifyOnTipOff || old?.favoriteClubIds != preferences.favoriteClubIds {
            rescheduleTipOffReminders()
        }
    }

    private func rescheduleTipOffReminders() {
        guard let preferences, !isDemo else { return }
        guard preferences.notifyOnTipOff else {
            NotificationService.removeTipOffReminders()
            return
        }
        let planned = NotificationPlanner.tipOffReminders(
            games: Array(games.values), favoriteClubIds: preferences.favoriteClubIds, data: staticData, now: Date()
        )
        NotificationService.replaceTipOffReminders(planned)
    }

    private func notifyFinals(before: [String: Game], incoming: [Game]) {
        guard let preferences, preferences.notifyOnFinal else { return }
        let messages = NotificationPlanner.finalResults(
            before: before, after: incoming, favoriteClubIds: preferences.favoriteClubIds,
            data: staticData, alreadyNotified: notifiedFinals
        )
        guard !messages.isEmpty else { return }
        NotificationService.deliver(messages)
        notifiedFinals.formUnion(messages.map(\.gameId))
        UserDefaults.standard.set(Array(notifiedFinals.suffix(300)), forKey: "notifiedFinals")
    }

    /// Background app refresh (best effort, iOS decides when): updates the favorites' results
    /// and posts final-result notifications.
    func backgroundRefresh() async {
        if preferences == nil {
            preferences = (try? context.fetch(FetchDescriptor<StoredPreferences>()).first)
                .flatMap { try? $0.loadPreferences().get() }
        }
        guard let preferences else { return }
        let leagues = Set(staticData.clubs.filter { preferences.favoriteClubIds.contains($0.id) }.map(\.league))
        await refresh(leagues: leagues, includeToday: true)
        scheduleBackgroundRefresh()
    }

    /// Asks iOS for the next background refresh: about 2 h after the next favorite tip-off,
    /// or in 30 minutes while a favorite game is running.
    func scheduleBackgroundRefresh() {
        guard let preferences, preferences.notifyOnFinal, !isDemo else { return }
        let now = Date()
        let favoriteGames = games.values.filter { $0.involvesAny(of: preferences.favoriteClubIds) && !$0.status.isOver }
        let running = favoriteGames.contains { $0.status.isLive || ($0.tipOff < now && now.timeIntervalSince($0.tipOff) < 4 * 3600) }
        let nextEnd = favoriteGames.map { $0.tipOff.addingTimeInterval(2 * 3600) }.filter { $0 > now }.min()
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        request.earliestBeginDate = running ? now.addingTimeInterval(30 * 60) : (nextEnd ?? now.addingTimeInterval(6 * 3600))
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            appendLog("Hintergrund-Aktualisierung planen", error: error.localizedDescription)
        }
    }

    /// Updates a single game (pull to refresh in the game detail).
    func refreshGame(id: String) async {
        guard let existing = games[id], !existing.status.isOver || existing.periodScores.isEmpty else { return }
        let provider = self.provider
        let error = await run("Spiel \(id)") {
            let game = try await provider.game(id: id)
            try store([game])
        }
        state = error.map(LoadState.failed) ?? .idle
        save()
    }

    // MARK: - Private

    private enum FetchKey {
        static let lastSuccess = "lastSuccess"
        static func schedule(_ league: LeagueID, _ season: String) -> String { "schedule.\(season).\(league.rawValue)" }
        static func standings(_ league: LeagueID, _ season: String) -> String { "standings.\(season).\(league.rawValue)" }
    }

    private func dates(_ key: (LeagueID) -> String) -> [LeagueID: Date] {
        var result: [LeagueID: Date] = [:]
        for league in LeagueID.allCases {
            if let date = fetchDates[key(league)] {
                result[league] = date
            }
        }
        return result
    }

    /// Runs one request; returns the user-facing error message on failure.
    private func run(_ label: String, _ operation: @MainActor () async throws -> Void) async -> String? {
        do {
            try await operation()
            appendLog(label, error: nil)
            return nil
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            appendLog(label, error: message)
            return message
        }
    }

    private func appendLog(_ request: String, error: String?) {
        log.append(FetchLogEntry(date: Date(), request: request, error: error))
        if log.count > 50 {
            log.removeFirst(log.count - 50)
        }
    }

    private func store(_ fetched: [Game]) throws {
        let current = fetched.filter { $0.season == season || $0.season.isEmpty }
        let before = games
        games = GameMerger.merge(cached: games, incoming: current)
        notifyFinals(before: before, incoming: current)
        guard !isDemo, !current.isEmpty else { return }

        let ids = current.map(\.id)
        let existing = try context.fetch(FetchDescriptor<CachedGame>(predicate: #Predicate { ids.contains($0.id) }))
        var records = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let encoder = JSONEncoder()
        for id in Set(ids) {
            guard let game = games[id] else { continue }
            let payload = try encoder.encode(game)
            if let record = records[id] {
                record.payload = payload
                record.tipOff = game.tipOff
            } else {
                let record = CachedGame(id: id, leagueRaw: game.league.rawValue, season: season, tipOff: game.tipOff, payload: payload)
                context.insert(record)
                records[id] = record
            }
        }
    }

    private func storeStandings(_ rows: [StandingRow], league: LeagueID, at date: Date) throws {
        standings[league] = rows
        guard !isDemo else { return }
        let key = "\(season).\(league.rawValue)"
        let payload = try JSONEncoder().encode(rows)
        let existing = try context.fetch(FetchDescriptor<CachedStandings>(predicate: #Predicate { $0.key == key }))
        if let record = existing.first {
            record.payload = payload
            record.fetchedAt = date
        } else {
            context.insert(CachedStandings(key: key, leagueRaw: league.rawValue, season: season, payload: payload, fetchedAt: date))
        }
    }

    private func setFetchDate(_ key: String, _ date: Date) {
        fetchDates[key] = date
        guard !isDemo else { return }
        do {
            let existing = try context.fetch(FetchDescriptor<FetchRecord>(predicate: #Predicate { $0.key == key }))
            if let record = existing.first {
                record.date = date
            } else {
                context.insert(FetchRecord(key: key, date: date))
            }
        } catch {
            appendLog("Abrufzeit speichern", error: error.localizedDescription)
        }
    }

    private func save() {
        guard !isDemo, context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            appendLog("Cache speichern", error: error.localizedDescription)
        }
    }
}
