import Foundation
import UIKit
import WidgetKit
import CourtsideCore

/// Writes what the widget needs into the App Group container: a small JSON snapshot and the
/// logos of the clubs in it. The widget itself never goes online.
@MainActor
enum WidgetBridge {
    private static var lastWritten: WidgetSnapshot?

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedContainer.appGroup)
    }

    static func update(games: [Game], preferences: UserPreferences, data: StaticData) {
        guard let container = containerURL else { return }
        let snapshot = WidgetSnapshot.make(games: games, favoriteClubIds: preferences.favoriteClubIds, data: data, now: Date())
        // Only rewrite and reload when something visible changed.
        if let lastWritten, lastWritten.games == snapshot.games, lastWritten.hasFavorites == snapshot.hasFavorites { return }
        do {
            try exportLogos(for: snapshot, into: container)
            let encoded = try JSONEncoder().encode(snapshot)
            try encoded.write(to: container.appendingPathComponent(SharedContainer.snapshotFile), options: .atomic)
            lastWritten = snapshot
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            // The widget then shows its last state; nothing in the app depends on it.
        }
    }

    /// Copies the logos (scaled to 160 px) from the asset catalog into the shared container.
    static func exportLogos(for snapshot: WidgetSnapshot, into container: URL) throws {
        let folder = container.appendingPathComponent(SharedContainer.logoFolder, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = Set(snapshot.games.flatMap { [$0.homeLogo, $0.awayLogo] }.compactMap { $0 })
        for file in files {
            let target = folder.appendingPathComponent(file)
            guard !FileManager.default.fileExists(atPath: target.path) else { continue }
            let asset = String(file.dropLast(4))  // ".png"
            guard let image = UIImage(named: asset) else { continue }
            let size = CGSize(width: 160, height: 160 * image.size.height / max(image.size.width, 1))
            let scaled = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
            try scaled.pngData()?.write(to: target, options: .atomic)
        }
    }
}
