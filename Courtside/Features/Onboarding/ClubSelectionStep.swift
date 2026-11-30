import SwiftUI
import CourtsideCore

struct ClubSelectionStep: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        let sections = model.sections
        List {
            if model.searchText.isEmpty {
                Section {
                    Text("Markiere deine Lieblingsclubs. Das ist optional – „In der Nähe“ zeigt immer alle Spiele.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(sections) { section in
                Section {
                    if section.clubs.isEmpty {
                        Text("Für diese Liga sind noch keine Clubs hinterlegt.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(section.clubs) { club in
                        ClubRow(
                            club: club,
                            city: model.staticData.venue(for: club)?.city,
                            isFavorite: model.selection.isFavorite(club.id)
                        ) {
                            model.toggleClub(club.id)
                        }
                    }
                } header: {
                    HStack {
                        Text(section.league.name)
                        Spacer()
                        if !section.clubs.isEmpty {
                            Button(model.selection.allSelected(section.clubs) ? "Keine" : "Alle auswählen") {
                                model.toggleAll(section.clubs)
                            }
                            .font(.caption.weight(.semibold))
                            .textCase(nil)
                        }
                    }
                }
            }
        }
        .overlay {
            if sections.isEmpty && !model.searchText.isEmpty {
                ContentUnavailableView.search(text: model.searchText)
            }
        }
        .searchable(text: $model.searchText, prompt: "Club oder Stadt suchen")
    }
}

private struct ClubRow: View {
    let club: Club
    let city: String?
    let isFavorite: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ClubLogo(club: club, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(club.name)
                    if let city {
                        Text(city)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .foregroundStyle(isFavorite ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(club.name)
        .accessibilityValue(isFavorite ? "Favorit" : "")
        .accessibilityHint("Doppeltippen, um den Favoriten zu ändern")
        .accessibilityAddTraits(isFavorite ? .isSelected : [])
    }
}

#Preview {
    NavigationStack {
        ClubSelectionStep(model: OnboardingModel(
            staticData: PreviewData.staticData,
            preferences: UserPreferences(selectedLeagues: [.bbl, .proA, .proB], favoriteClubIds: ["preview-a"]),
            includesLocationStep: true
        ))
        .navigationTitle("Clubs wählen")
    }
}
