import Foundation
import SwiftData
import CourtsideCore

/// Cached game. The game itself is stored as JSON; `tipOff`, `season` and `leagueRaw` are
/// kept as columns for queries.
@Model
final class CachedGame {
    @Attribute(.unique) var id: String
    var leagueRaw: String
    var season: String
    var tipOff: Date
    var payload: Data

    init(id: String, leagueRaw: String, season: String, tipOff: Date, payload: Data) {
        self.id = id
        self.leagueRaw = leagueRaw
        self.season = season
        self.tipOff = tipOff
        self.payload = payload
    }

    func decoded() throws -> Game {
        try JSONDecoder().decode(Game.self, from: payload)
    }
}

@Model
final class CachedStandings {
    @Attribute(.unique) var key: String
    var leagueRaw: String
    var season: String
    var payload: Data
    var fetchedAt: Date

    init(key: String, leagueRaw: String, season: String, payload: Data, fetchedAt: Date) {
        self.key = key
        self.leagueRaw = leagueRaw
        self.season = season
        self.payload = payload
        self.fetchedAt = fetchedAt
    }
}

/// When something was last fetched successfully, e.g. `schedule.2026-2027.bbl`.
@Model
final class FetchRecord {
    @Attribute(.unique) var key: String
    var date: Date

    init(key: String, date: Date) {
        self.key = key
        self.date = date
    }
}
