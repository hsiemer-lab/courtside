import Foundation
import SwiftData
import CourtsideCore

/// Persisted user preferences. The preferences themselves are stored as JSON so that new
/// fields can be added to `UserPreferences` without a SwiftData migration; missing fields
/// fall back to their defaults when decoding.
@Model
final class StoredPreferences {
    var payload: Data
    var hasCompletedOnboarding: Bool
    var updatedAt: Date

    init(payload: Data, hasCompletedOnboarding: Bool, updatedAt: Date = .now) {
        self.payload = payload
        self.hasCompletedOnboarding = hasCompletedOnboarding
        self.updatedAt = updatedAt
    }

    func loadPreferences() -> Result<UserPreferences, any Error> {
        Result { try UserPreferences.decoded(from: payload) }
    }
}

@MainActor
enum PreferencesStore {
    /// Saves the preferences and marks the onboarding as completed. There is only ever one record.
    static func save(_ preferences: UserPreferences, in context: ModelContext) throws {
        let payload = try preferences.encoded()
        let records = try context.fetch(FetchDescriptor<StoredPreferences>())
        if let record = records.first {
            record.payload = payload
            record.hasCompletedOnboarding = true
            record.updatedAt = .now
            for duplicate in records.dropFirst() {
                context.delete(duplicate)
            }
        } else {
            context.insert(StoredPreferences(payload: payload, hasCompletedOnboarding: true))
        }
        try context.save()
    }
}
