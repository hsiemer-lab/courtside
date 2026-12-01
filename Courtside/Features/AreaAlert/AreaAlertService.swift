import CoreLocation
import Foundation
import Observation
import SwiftData
import UIKit
import CourtsideCore

/// Reported games: one entry per game and day (`AreaAlertPlanner.reportKey`).
@Model
final class AreaAlertReport {
    @Attribute(.unique) var key: String
    var date: Date

    init(key: String, date: Date) {
        self.key = key
        self.date = date
    }
}

/// "Heute in deiner Nähe": checks today's games near the user on significant location
/// changes and once a day, and posts one notification per new game. Without "Always"
/// permission it only feeds the card in "Meine Spiele". When the alarm is off, no location
/// is monitored in the background.
@MainActor
@Observable
final class AreaAlertService: NSObject, CLLocationManagerDelegate {
    private(set) var authorization: CLAuthorizationStatus
    private(set) var lastLocation: GeoPoint?
    private(set) var lastCheck: Date?
    private(set) var lastResult: String?
    private(set) var isMonitoring = false
    private(set) var preferences: UserPreferences?

    @ObservationIgnored private let manager: CLLocationManager
    @ObservationIgnored private let repository: GameRepository
    @ObservationIgnored private let staticData: StaticData
    @ObservationIgnored private let context: ModelContext

    private static let latitudeKey = "areaAlert.lastLatitude"
    private static let longitudeKey = "areaAlert.lastLongitude"
    private static let dailyCheckKey = "areaAlert.lastDailyCheckDay"

    init(repository: GameRepository, staticData: StaticData, context: ModelContext) {
        let manager = CLLocationManager()
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        self.manager = manager
        self.repository = repository
        self.staticData = staticData
        self.context = context
        self.authorization = manager.authorizationStatus
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.latitudeKey) != nil {
            lastLocation = GeoPoint(latitude: defaults.double(forKey: Self.latitudeKey), longitude: defaults.double(forKey: Self.longitudeKey))
        }
        super.init()
        manager.delegate = self
        preferences = (try? context.fetch(FetchDescriptor<StoredPreferences>()).first).flatMap { try? $0.loadPreferences().get() }
        updateMonitoring()
    }

    var settings: AreaAlertSettings { preferences?.areaAlert ?? AreaAlertSettings() }
    var hasAlwaysPermission: Bool { authorization == .authorizedAlways }
    var canLocate: Bool { authorization == .authorizedAlways || authorization == .authorizedWhenInUse }

    func apply(preferences: UserPreferences) {
        self.preferences = preferences
        updateMonitoring()
    }

    /// Starts significant-change monitoring only while the alarm is on and "Always" is granted.
    func updateMonitoring() {
        let shouldMonitor = settings.isEnabled && hasAlwaysPermission && CLLocationManager.significantLocationChangeMonitoringAvailable()
        if shouldMonitor && !isMonitoring {
            manager.startMonitoringSignificantLocationChanges()
            isMonitoring = true
        } else if !shouldMonitor && isMonitoring {
            manager.stopMonitoringSignificantLocationChanges()
            isMonitoring = false
        }
    }

    func requestAlwaysPermission() {
        manager.requestAlwaysAuthorization()
    }

    /// Fresh position for the feed card while the app is open.
    func refreshLocationInForeground() {
        guard settings.isEnabled, canLocate else { return }
        manager.requestLocation()
    }

    /// Games for the card in "Meine Spiele": today, not started yet, in the radius.
    func cardMatches() -> [AreaAlertMatch] {
        guard settings.isEnabled, let preferences, let lastLocation else { return [] }
        return AreaAlertPlanner.matches(
            games: Array(repository.games.values), data: staticData, settings: settings,
            favoriteClubIds: preferences.favoriteClubIds, location: lastLocation, now: Date(), minimumLeadTime: 0
        )
    }

    /// Checks for new games near the last known location and notifies once per game and day.
    func check(trigger: String) async {
        guard settings.isEnabled, let preferences else { return }
        guard let location = lastLocation else {
            lastResult = "\(trigger): noch kein Standort bekannt"
            return
        }
        var leagues = settings.leagues
        if settings.includeFavoritesAlways {
            leagues.formUnion(staticData.clubs.filter { preferences.favoriteClubIds.contains($0.id) }.map(\.league))
        }
        await repository.refresh(leagues: leagues, includeToday: true)

        let now = Date()
        lastCheck = now
        let matches = AreaAlertPlanner.matches(
            games: Array(repository.games.values), data: staticData, settings: settings,
            favoriteClubIds: preferences.favoriteClubIds, location: location, now: now
        )
        let new = AreaAlertPlanner.unreported(matches, reportedKeys: reportedKeys(), now: now)
        guard let notification = AreaAlertPlanner.notification(for: new, data: staticData) else {
            lastResult = "\(trigger): keine neuen Spiele im Umkreis"
            return
        }
        guard hasAlwaysPermission else {
            lastResult = "\(trigger): \(new.count) Spiel(e) – ohne „Immer“ nur als Karte in „Meine Spiele“"
            return
        }
        NotificationService.deliverAreaAlert(notification)
        markReported(notification.gameIds, now: now)
        lastResult = "\(trigger): Mitteilung zu \(new.count) Spiel(en) gesendet"
    }

    /// Daily check from the background task, once per day after the chosen hour.
    func dailyCheckIfDue() async {
        guard settings.isEnabled else { return }
        let now = Date()
        let today = BerlinTime.isoDay(now)
        let hour = BerlinTime.calendar.component(.hour, from: now)
        guard hour >= settings.notifyHour, UserDefaults.standard.string(forKey: Self.dailyCheckKey) != today else { return }
        UserDefaults.standard.set(today, forKey: Self.dailyCheckKey)
        await check(trigger: "Täglicher Check")
    }

    /// Next time the background task should run for the daily check; nil if the alarm is off.
    func nextBackgroundCheckDate() -> Date? {
        guard settings.isEnabled else { return nil }
        return AreaAlertPlanner.nextDailyCheck(hour: settings.notifyHour, now: Date())
    }

    #if DEBUG
    func resetReports() {
        try? context.delete(model: AreaAlertReport.self)
        try? context.save()
        UserDefaults.standard.removeObject(forKey: Self.dailyCheckKey)
        lastResult = "Meldungen von heute zurückgesetzt"
    }
    #endif

    // MARK: - Reports

    private func reportedKeys() -> Set<String> {
        let reports = (try? context.fetch(FetchDescriptor<AreaAlertReport>())) ?? []
        return Set(reports.map(\.key))
    }

    private func markReported(_ gameIds: [String], now: Date) {
        for gameId in gameIds {
            context.insert(AreaAlertReport(key: AreaAlertPlanner.reportKey(gameId: gameId, now: now), date: now))
        }
        // Keep one week.
        let cutoff = now.addingTimeInterval(-7 * 86400)
        if let old = try? context.fetch(FetchDescriptor<AreaAlertReport>(predicate: #Predicate { $0.date < cutoff })) {
            for report in old {
                context.delete(report)
            }
        }
        try? context.save()
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            self.updateMonitoring()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        let point = GeoPoint(latitude: coordinate.latitude, longitude: coordinate.longitude)
        Task { @MainActor in
            await self.handle(location: point)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let message = error.localizedDescription
        Task { @MainActor in
            self.lastResult = "Standort nicht verfügbar: \(message)"
        }
    }

    private func handle(location: GeoPoint) async {
        let previous = lastLocation
        lastLocation = location
        UserDefaults.standard.set(location.latitude, forKey: Self.latitudeKey)
        UserDefaults.standard.set(location.longitude, forKey: Self.longitudeKey)
        // Significant change (or first fix): check right away.
        if previous == nil || previous.map({ $0.distanceKm(to: location) >= 1 }) == true || UIApplication.shared.applicationState != .active {
            await check(trigger: "Ortswechsel")
        }
    }
}
