import SwiftUI
import CourtsideCore

struct LeagueSelectionStep: View {
    let model: OnboardingModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 10) {
                    CourtsideWordmark(size: 40, color: .white)
                    Text("Deutscher Profi-Basketball an einem Ort – BBL, ProA, ProB und DBBL.")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.8))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .padding(.horizontal)
                .background { ArenaBackground() }
                .clipShape(RoundedRectangle(cornerRadius: 20))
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
                LeagueLogo(league: league, size: 56)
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
