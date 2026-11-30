import Foundation

/// Source of dynamic game data. Implementations map provider responses into own models;
/// provider types never leave the adapter.
public protocol GameDataProvider: Sendable {
    func schedule(league: LeagueID, season: String) async throws -> [Game]
    /// All games of the given leagues on one calendar day in Europe/Berlin.
    func games(on day: Date, leagues: Set<LeagueID>) async throws -> [Game]
    func liveGames(leagues: Set<LeagueID>) async throws -> [Game]
    func game(id: String) async throws -> Game
    func standings(league: LeagueID, season: String) async throws -> [StandingRow]
}

public enum GameDataError: LocalizedError, Sendable, Equatable {
    case missingAPIKey
    case http(status: Int)
    case provider(message: String)
    case decoding(String)
    case notFound
    case network(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            "Kein API-Key für den Datenanbieter hinterlegt."
        case .http(let status):
            "Der Datenanbieter antwortet mit Fehler \(status)."
        case .provider(let message):
            "Der Datenanbieter meldet: \(message)"
        case .decoding:
            "Die Antwort des Datenanbieters konnte nicht gelesen werden."
        case .notFound:
            "Das Spiel wurde nicht gefunden."
        case .network:
            "Keine Verbindung zum Datenanbieter."
        }
    }
}

/// Minimal HTTP abstraction so providers can be tested without network.
public protocol HTTPClient: Sendable {
    func get(_ url: URL, headers: [String: String]) async throws -> (data: Data, status: Int)
    func post(_ url: URL, body: Data, headers: [String: String]) async throws -> (data: Data, status: Int)
}
