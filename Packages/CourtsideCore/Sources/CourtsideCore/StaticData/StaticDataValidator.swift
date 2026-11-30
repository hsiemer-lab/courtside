import Foundation

public struct ValidationIssue: Equatable, Sendable, CustomStringConvertible {
    public let subject: String
    public let message: String

    public init(subject: String, message: String) {
        self.subject = subject
        self.message = message
    }

    public var description: String { "\(subject): \(message)" }
}

/// Checks `clubs.json` for consistency. Entries marked `todo` may have missing values, but
/// every value that is present must be valid.
public enum StaticDataValidator {
    /// Rough bounding box of Germany.
    static let latitudeRange = 47.2...55.1
    static let longitudeRange = 5.8...15.1

    public static func validate(_ data: StaticData) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []
        issues += duplicateIssues(data.leagues.map(\.id.rawValue), kind: "Liga")
        issues += duplicateIssues(data.clubs.map(\.id), kind: "Club")
        issues += duplicateIssues(data.venues.map(\.id), kind: "Halle")

        let leagueIDs = Set(data.leagues.map(\.id))
        let venueIDs = Set(data.venues.map(\.id))

        for league in data.leagues {
            if league.season != data.season {
                issues.append(.init(subject: "Liga \(league.id.rawValue)",
                                    message: "Saison \(league.season) passt nicht zu \(data.season)"))
            }
        }

        for club in data.clubs {
            issues += validate(club, leagueIDs: leagueIDs, venueIDs: venueIDs)
        }
        for venue in data.venues {
            issues += validate(venue)
        }
        return issues
    }

    static func validate(_ club: Club, leagueIDs: Set<LeagueID>, venueIDs: Set<String>) -> [ValidationIssue] {
        let subject = "Club \(club.id)"
        var issues: [ValidationIssue] = []
        if club.id.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(.init(subject: subject, message: "ID fehlt"))
        }
        if club.name.trimmingCharacters(in: .whitespaces).isEmpty {
            issues.append(.init(subject: subject, message: "Name fehlt"))
        }
        if !leagueIDs.contains(club.league) {
            issues.append(.init(subject: subject, message: "Liga \(club.league.rawValue) ist nicht definiert"))
        }
        if !venueIDs.contains(club.venueId) {
            issues.append(.init(subject: subject, message: "Halle \(club.venueId) ist nicht definiert"))
        }
        for (field, url) in [("website", club.website), ("ticketURL", club.ticketURL), ("newsFeedURL", club.newsFeedURL)] {
            if let url, !isValidWebURL(url) {
                issues.append(.init(subject: subject, message: "\(field) ist keine gültige http(s)-URL: \(url)"))
            }
        }
        if let hex = club.primaryColorHex, !isValidHexColor(hex) {
            issues.append(.init(subject: subject, message: "primaryColorHex muss #RRGGBB sein: \(hex)"))
        }
        if !club.todo {
            if club.website == nil {
                issues.append(.init(subject: subject, message: "website fehlt (oder als todo markieren)"))
            }
        }
        return issues
    }

    static func validate(_ venue: Venue) -> [ValidationIssue] {
        let subject = "Halle \(venue.id)"
        var issues: [ValidationIssue] = []

        if (venue.latitude == nil) != (venue.longitude == nil) {
            issues.append(.init(subject: subject, message: "nur eine der beiden Koordinaten ist gesetzt"))
        }
        if let lat = venue.latitude, let lon = venue.longitude,
           !(latitudeRange.contains(lat) && longitudeRange.contains(lon)) {
            issues.append(.init(subject: subject, message: "Koordinaten liegen nicht in Deutschland: \(lat), \(lon)"))
        }
        if let postalCode = venue.postalCode, !isValidPostalCode(postalCode) {
            issues.append(.init(subject: subject, message: "PLZ muss fünfstellig sein: \(postalCode)"))
        }

        if !venue.todo {
            let required: [(String, String?)] = [
                ("name", venue.name), ("street", venue.street),
                ("postalCode", venue.postalCode), ("city", venue.city)
            ]
            for (field, value) in required where value?.trimmingCharacters(in: .whitespaces).isEmpty ?? true {
                issues.append(.init(subject: subject, message: "\(field) fehlt (oder als todo markieren)"))
            }
            if !venue.hasCoordinates {
                issues.append(.init(subject: subject, message: "Koordinaten fehlen (oder als todo markieren)"))
            }
        }
        return issues
    }

    static func duplicateIssues(_ ids: [String], kind: String) -> [ValidationIssue] {
        var seen: Set<String> = []
        var reported: Set<String> = []
        var issues: [ValidationIssue] = []
        for id in ids {
            if !seen.insert(id).inserted, reported.insert(id).inserted {
                issues.append(.init(subject: "\(kind) \(id)", message: "ID ist doppelt vergeben"))
            }
        }
        return issues
    }

    static func isValidWebURL(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return false }
        guard let host = url.host, host.contains(".") else { return false }
        return true
    }

    static func isValidHexColor(_ hex: String) -> Bool {
        guard hex.count == 7, hex.first == "#" else { return false }
        return hex.dropFirst().allSatisfy(\.isHexDigit)
    }

    static func isValidPostalCode(_ code: String) -> Bool {
        code.count == 5 && code.allSatisfy { $0.isASCII && $0.isNumber }
    }
}
