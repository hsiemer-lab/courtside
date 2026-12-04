import ActivityKit
import Foundation
import Observation
import CourtsideCore

/// Live Activities for games the user follows. Updated locally whenever the app has new
/// data (live polling while the app is active); without a server they are not updated in the
/// background.
@MainActor
@Observable
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private(set) var followedGameIds: Set<String> = []
    private(set) var lastError: String?

    private init() {
        followedGameIds = Set(Activity<GameActivityAttributes>.activities.map(\.attributes.gameId))
    }

    var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func isFollowing(_ gameId: String) -> Bool {
        followedGameIds.contains(gameId)
    }

    func start(game: Game, data: StaticData) {
        guard !isFollowing(game.id) else { return }
        if let container = WidgetBridge.containerURL {
            let single = WidgetSnapshot(generatedAt: Date(), games: [WidgetGame(game: game, data: data)], hasFavorites: true)
            try? WidgetBridge.exportLogos(for: single, into: container)
        }
        let attributes = GameActivityAttributes(game: WidgetGame(game: game, data: data))
        let state = GameActivityAttributes.ContentState(game: game)
        do {
            _ = try Activity.request(
                attributes: attributes,
                content: ActivityContent(state: state, staleDate: Date().addingTimeInterval(15 * 60))
            )
            followedGameIds.insert(game.id)
            lastError = nil
        } catch {
            lastError = "Live-Aktivität konnte nicht gestartet werden. (\(error.localizedDescription))"
        }
    }

    func stop(gameId: String) {
        let activities = Activity<GameActivityAttributes>.activities.filter { $0.attributes.gameId == gameId }
        followedGameIds.remove(gameId)
        for activity in activities {
            Task { await activity.end(nil, dismissalPolicy: .immediate) }
        }
    }

    /// Pushes the latest scores into running activities; finished games end after 15 minutes.
    func update(with games: [String: Game]) {
        for activity in Activity<GameActivityAttributes>.activities {
            guard let game = games[activity.attributes.gameId] else { continue }
            let state = GameActivityAttributes.ContentState(game: game)
            guard state != activity.content.state else { continue }
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(15 * 60))
            if game.status.isOver {
                followedGameIds.remove(game.id)
                Task { await activity.end(content, dismissalPolicy: .after(Date().addingTimeInterval(15 * 60))) }
            } else {
                Task { await activity.update(content) }
            }
        }
    }
}
