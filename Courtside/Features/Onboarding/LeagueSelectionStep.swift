import SwiftUI
import CourtsideCore

struct LeagueSelectionStep: View {
    let model: OnboardingModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Welche Ligen möchtest du verfolgen? Du kannst mehrere auswählen.")
                    .foregroundStyle(.secondary)
                ForEach(model.staticData.orderedLeagues) { league in
                    LeagueCard(
                        league: league,
                        clubCount: model.clubCount(in: league.id),
                        isSelected: model.selection.isSelected(league.id)
                    ) {
                        model.toggleLeague(league.id)
                    }
                }
            }
            .padding()
        }
    }
}

private struct LeagueCard: View {
    let league: League
    let clubCount: Int
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 16) {
                // Neutral badge instead of league logos (trademarks, see PLAN.md § 8).
                Text(league.shortName)
                    .font(.headline)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(.tint.opacity(0.15)))
                VStack(alignment: .leading, spacing: 4) {
                    Text(league.name)
                        .font(.headline)
                        .multilineTextAlignment(.leading)
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(.secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var subtitle: String {
        let clubs = clubCount == 0 ? "noch keine Clubs hinterlegt" : "\(clubCount) Clubs"
        return "\(league.gender.label) · \(clubs)"
    }
}

#Preview {
    LeagueSelectionStep(model: OnboardingModel(
        staticData: PreviewData.staticData,
        preferences: PreviewData.preferences,
        includesLocationStep: true
    ))
}
