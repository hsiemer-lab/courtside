import Foundation
import CourtsideCore

enum StaticDataLoadError: LocalizedError, Sendable {
    case missingFile
    case unreadable(String)

    var errorDescription: String? {
        switch self {
        case .missingFile:
            "Die Datei clubs.json fehlt in der App."
        case .unreadable(let reason):
            "Die Datei clubs.json konnte nicht gelesen werden: \(reason)"
        }
    }
}

/// Loads the curated master data (`clubs.json`) from the app bundle.
enum BundleStaticData {
    static func load(from bundle: Bundle = .main) -> Result<StaticData, StaticDataLoadError> {
        guard let url = bundle.url(forResource: "clubs", withExtension: "json") else {
            return .failure(.missingFile)
        }
        do {
            let data = try Data(contentsOf: url)
            return .success(try StaticData.decode(from: data))
        } catch {
            return .failure(.unreadable(String(describing: error)))
        }
    }
}
