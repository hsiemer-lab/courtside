import SwiftUI
import CourtsideCore

/// One game in a list: both teams with score, status and date.
struct GameRow: View {
    let game: Game
    var showsDate = true
    var showsLeague = false

    @Environment(\.appContext) private var context

    private var homeName: String { context.teamName(game.homeClubId, fallback: game.homeTeamName) }
    private var awayName: String { context.teamName(game.awayClubId, fallback: game.awayTeamName) }

    private enum Side { case home, away }

    private var winner: Side? {
        guard game.status == .finished, let home = game.homeScore, let away = game.awayScore, home != away else { return nil }
        return home > away ? .home : .away
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                teamLine(game.homeClubId, homeName, score: game.homeScore, isWinner: winner == .home)
                teamLine(game.awayClubId, awayName, score: game.awayScore, isWinner: winner == .away)
            }
            VStack(alignment: .trailing, spacing: 2) {
                if game.status.isLive {
                    LiveBadge()
                }
                Text(GamePresentation.statusText(game))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(game.status.isLive ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                if showsDate {
                    Text(BerlinTime.shortDay(game.tipOff))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if showsLeague, let league = context.staticData.league(game.league) {
                    Text(league.shortName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(minWidth: 72, alignment: .trailing)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func teamLine(_ clubId: String, _ name: String, score: Int?, isWinner: Bool) -> some View {
        HStack(spacing: 6) {
            ClubLogo(club: context.staticData.club(clubId), fallbackName: name, size: 22)
            Text(name)
                .fontWeight(isWinner ? .semibold : .regular)
                .lineLimit(1)
            if context.isFavorite(clubId) {
                Image(systemName: "star.fill")
                    .font(.caption2)
                    .foregroundStyle(.tint)
            }
            Spacer(minLength: 4)
            if let score {
                Text("\(score)")
                    .font(Theme.scoreboard(19, weight: isWinner ? .heavy : .semibold))
                    .monospacedDigit()
                    .foregroundStyle(isWinner ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                    .contentTransition(.numericText())
                    .animation(.snappy, value: score)
            }
        }
    }

    private var accessibilityText: String {
        var parts = ["\(homeName) gegen \(awayName)"]
        if let home = game.homeScore, let away = game.awayScore {
            parts.append("\(home) zu \(away)")
        }
        if game.status.isLive {
            parts.append("live")
        }
        parts.append(GamePresentation.statusText(game))
        if showsDate {
            parts.append(BerlinTime.longDay(game.tipOff))
        }
        return parts.joined(separator: ", ")
    }
}

struct LiveBadge: View {
    var body: some View {
        Text("LIVE")
            .font(.caption2.bold())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(.red))
            .accessibilityHidden(true)
    }
}

#Preview {
    List {
        ForEach(Array(PreviewData.repository.games.values.prefix(6))) { game in
            GameRow(game: game, showsLeague: true)
        }
    }
    .previewEnvironment()
}
