import BackgroundTasks
import Foundation
import Observation
import UIKit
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

    // MARK: Area alert

    static let ticketsAction = "TICKETS"
    static let routeAction = "ROUTE"
    static let detailsAction = "DETAILS"

    /// Action buttons of the area alert: "Tickets" or "Club-Website", "Route", "Details".
    static func registerCategories() {
        let route = UNNotificationAction(identifier: routeAction, title: "Route", options: [.foreground])
        let details = UNNotificationAction(identifier: detailsAction, title: "Details", options: [.foreground])
        let tickets = UNNotificationAction(identifier: ticketsAction, title: "Tickets", options: [.foreground])
        let website = UNNotificationAction(identifier: ticketsAction, title: "Club-Website", options: [.foreground])
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: "AREA_TICKETS", actions: [tickets, route, details], intentIdentifiers: []),
            UNNotificationCategory(identifier: "AREA_WEBSITE", actions: [website, route, details], intentIdentifiers: []),
            UNNotificationCategory(identifier: "AREA_NOLINK", actions: [route, details], intentIdentifiers: [])
        ])
    }

    static func deliverAreaAlert(_ notification: AreaAlertNotification) {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        content.categoryIdentifier = notification.hasTicketShop ? "AREA_TICKETS" : (notification.ticketURL != nil ? "AREA_WEBSITE" : "AREA_NOLINK")
        var info: [String: String] = ["gameId": notification.primaryGameId]
        info["ticketURL"] = notification.ticketURL?.absoluteString
        info["directionsURL"] = notification.directionsURL?.absoluteString
        content.userInfo = info
        let identifier = "area-\(BerlinTime.isoDay(Date()))-\(notification.primaryGameId)"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil)) { _ in }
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

/// Shows notifications also while the app is open and handles their buttons.
final class NotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationPresenter()

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        let gameId = info["gameId"] as? String
        let ticketURL = (info["ticketURL"] as? String).flatMap { URL(string: $0) }
        let directionsURL = (info["directionsURL"] as? String).flatMap { URL(string: $0) }
        await MainActor.run {
            switch action {
            case NotificationService.ticketsAction:
                if let ticketURL { UIApplication.shared.open(ticketURL) }
            case NotificationService.routeAction:
                if let directionsURL { UIApplication.shared.open(directionsURL) }
            default:
                if let gameId { DeepLinkRouter.shared.open(gameId: gameId) }
            }
        }
    }
}

struct GameLink: Identifiable, Hashable {
    let id: String
}

/// Opens a game detail from a notification ("Details" or tap).
@MainActor
@Observable
final class DeepLinkRouter {
    static let shared = DeepLinkRouter()

    var pendingGame: GameLink?

    func open(gameId: String) {
        pendingGame = GameLink(id: gameId)
    }
}

/// One background app refresh request for all purposes (final results, daily area check):
/// iOS keeps only one request per identifier, so the earliest wanted date wins.
@MainActor
enum BackgroundScheduler {
    static func schedule(_ dates: [Date?], repository: GameRepository) {
        guard let earliest = dates.compactMap({ $0 }).min() else {
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: GameRepository.backgroundTaskIdentifier)
            return
        }
        let request = BGAppRefreshTaskRequest(identifier: GameRepository.backgroundTaskIdentifier)
        request.earliestBeginDate = earliest
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            repository.logBackgroundError(error.localizedDescription)
        }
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
