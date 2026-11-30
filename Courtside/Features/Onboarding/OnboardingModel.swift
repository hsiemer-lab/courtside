import Foundation
import Observation
import SwiftData
import CourtsideCore

@MainActor
@Observable
final class OnboardingModel {
    enum Step: Int, CaseIterable {
        case leagues
        case clubs
        case location

        var title: String {
            switch self {
            case .leagues: "Ligen wählen"
            case .clubs: "Clubs wählen"
            case .location: "Standort"
            }
        }
    }

    let staticData: StaticData
    let steps: [Step]
    var step: Step = .leagues
    var selection: OnboardingSelection
    var searchText = ""
    var isShowingSaveError = false
    private(set) var saveErrorMessage = ""

    private let basePreferences: UserPreferences

    init(staticData: StaticData, preferences: UserPreferences, includesLocationStep: Bool) {
        self.staticData = staticData
        self.basePreferences = preferences
        self.selection = OnboardingSelection(preferences: preferences)
        self.steps = includesLocationStep ? Step.allCases : [.leagues, .clubs]
    }

    var stepNumber: Int { (steps.firstIndex(of: step) ?? 0) + 1 }
    var isFirstStep: Bool { step == steps.first }
    var isLastStep: Bool { step == steps.last }
    var canGoForward: Bool { step != .leagues || selection.canContinueFromLeagues }

    var sections: [ClubSection] { selection.sections(in: staticData, searchText: searchText) }

    func clubCount(in league: LeagueID) -> Int { staticData.clubs(in: league).count }

    func toggleLeague(_ league: LeagueID) {
        selection.toggleLeague(league, clubs: staticData.clubs)
    }

    func toggleClub(_ clubId: String) {
        selection.toggleClub(clubId)
    }

    func toggleAll(_ clubs: [Club]) {
        if selection.allSelected(clubs) {
            selection.deselectAll(clubs)
        } else {
            selection.selectAll(clubs)
        }
    }

    func next() {
        guard canGoForward, let index = steps.firstIndex(of: step), index + 1 < steps.count else { return }
        searchText = ""
        step = steps[index + 1]
    }

    func back() {
        guard let index = steps.firstIndex(of: step), index > 0 else { return }
        step = steps[index - 1]
    }

    /// Saves the selection. Returns `false` and shows an error if saving failed.
    func save(in context: ModelContext) -> Bool {
        let preferences = selection.applied(to: basePreferences, clubs: staticData.clubs)
        do {
            try PreferencesStore.save(preferences, in: context)
            return true
        } catch {
            saveErrorMessage = "Deine Auswahl konnte nicht gespeichert werden. (\(error.localizedDescription))"
            isShowingSaveError = true
            return false
        }
    }
}
