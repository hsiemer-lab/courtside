import SwiftUI
import CourtsideCore

/// Placeholder ad slot in the style of a league, shown only in demo mode. It shows where a
/// league partner could advertise; it does not invent ad copy for real companies.
struct DemoAdBanner: View {
    let league: League
    let placement: String

    @Environment(GameRepository.self) private var repository

    var body: some View {
        if repository.isDemo {
            Section {
                HStack(spacing: 14) {
                    LeagueLogo(league: league, size: 54)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 12).fill(.white))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Partner-Werbefläche")
                            .font(.caption.weight(.heavy).width(.condensed))
                            .textCase(.uppercase)
                            .foregroundStyle(Theme.scoreOrange)
                        Text(league.name)
                            .font(.headline.width(.condensed))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                        Text("Platz für Sponsoren und Partner der Liga · \(placement)")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14)
                .overlay(alignment: .topTrailing) {
                    Text("Anzeige · Demo")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.2)))
                        .foregroundStyle(.white)
                        .padding(8)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(
                    LinearGradient(colors: [Theme.arena, Theme.arenaLight.opacity(0.9), Theme.scoreOrange.opacity(0.35)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                )
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Demo-Anzeige: Partner-Werbefläche \(league.name)")
            }
        }
    }
}

#Preview {
    List {
        DemoAdBanner(league: PreviewData.staticData.leagues[0], placement: "Feed")
    }
    .previewEnvironment()
}
