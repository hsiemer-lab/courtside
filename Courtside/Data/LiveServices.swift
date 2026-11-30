import Foundation
import Observation
import UserNotifications
import CourtsideCore

/// Local notifications: tip-off reminders (scheduled, reliable) and final results (posted
/// when an update finds a finished game, best effort in the background).
@MainActor
enum NotificationService {
    private static let scheduledIdsKey = "scheduledTipOffIds"

    static func requestAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                continuation.resume(returning: granted)
            }
        }
    }

    static func replaceTipOffReminders(_ planned: [PlannedNotification]) {
        removeTipOffReminders()
        planned.forEach(add)
        UserDefaults.standard.set(planned.map(\.id), forKey: scheduledIdsKey)
    }

    static func removeTipOffReminders() {
        let previous = UserDefaults.standard.stringArray(forKey: scheduledIdsKey) ?? []
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: previous)
        UserDefaults.standard.removeObject(forKey: scheduledIdsKey)
    }

    static func deliver(_ planned: [PlannedNotification]) {
        planned.forEach(add)
    }

    private static func add(_ item: PlannedNotification) {
        let content = UNMutableNotificationContent()
        content.title = item.title
        content.body = item.body
        content.sound = .default
        content.userInfo = ["gameId": item.gameId]
        let trigger: UNNotificationTrigger? = item.date.map { date in
            UNCalendarNotificationTrigger(
                dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date),
                repeats: false
            )
        }
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)) { _ in }
    }
}

/// Shows notifications also while the app is open.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

/// Polls live scores while the app is in the foreground and a game is live or about to
/// start (`LivePollingPolicy`). Without such a game it only checks the cache once a minute
/// and makes no request.
@MainActor
@Observable
final class LiveUpdater {
    private(set) var activeLeagues: Set<LeagueID> = []
    private(set) var nextPoll: Date?
    private(set) var consecutiveErrors = 0
    private(set) var requestCount = 0

    var isActive: Bool { !activeLeagues.isEmpty }

    func run(repository: GameRepository) async {
        while !Task.isCancelled {
            let leagues = LivePollingPolicy.activeLeagues(games: Array(repository.games.values), now: Date())
            activeLeagues = leagues
            let delay: TimeInterval
            if leagues.isEmpty {
                nextPoll = nil
                delay = 60
            } else {
                requestCount += 1
                let success = await repository.refreshLive(leagues: leagues)
                consecutiveErrors = success ? 0 : consecutiveErrors + 1
                delay = LivePollingPolicy.interval(consecutiveErrors: consecutiveErrors)
                nextPoll = Date().addingTimeInterval(delay)
            }
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                break
            }
        }
        activeLeagues = []
        nextPoll = nil
    }
}
