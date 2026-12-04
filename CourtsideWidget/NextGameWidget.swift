import SwiftUI
import WidgetKit
import CourtsideCore

struct NextGameEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct NextGameProvider: TimelineProvider {
    func placeholder(in context: Context) -> NextGameEntry {
        NextGameEntry(date: Date(), snapshot: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextGameEntry) -> Void) {
        completion(NextGameEntry(date: Date(), snapshot: context.isPreview ? (SharedStore.snapshot() ?? Self.sample) : (SharedStore.snapshot() ?? .empty)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextGameEntry>) -> Void) {
        let now = Date()
        let snapshot = SharedStore.snapshot() ?? .empty
        let entry = NextGameEntry(date: now, snapshot: snapshot)
        completion(Timeline(entries: [entry], policy: .after(snapshot.nextRefresh(after: now))))
    }

    /// Fictional sample for the widget gallery.
    static let sample = WidgetSnapshot(
        generatedAt: Date(),
        games: [
            WidgetGame(id: "sample", leagueShortName: "BBL", homeName: "Beispielstadt Baskets", awayName: "Musterhausen Riders",
                       homeShortName: "Beispielstadt", awayShortName: "Musterhausen", homeLogo: nil, awayLogo: nil,
                       homeColorHex: "#E8590C", tipOff: Date().addingTimeInterval(3 * 3600), isLive: false, isFinished: false,
                       statusText: "19:30", homeScore: nil, awayScore: nil, venueName: "Beispielarena")
        ],
        hasFavorites: true
    )
}

struct NextGameWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NextGameWidget", provider: NextGameProvider()) { entry in
            NextGameWidgetView(entry: entry)
        }
        .configurationDisplayName("Nächstes Spiel")
        .description("Live-Stand oder nächstes Spiel deiner Lieblingsclubs.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline])
    }
}

struct NextGameWidgetView: View {
    let entry: NextGameEntry
    @Environment(\.widgetFamily) private var family

    private var featured: WidgetGame? { entry.snapshot.games.first }

    var body: some View {
        content
            .containerBackground(for: .widget) {
                WidgetTheme.background(featured?.homeColorHex)
            }
            .widgetURL(featured?.deepLink)
    }

    @ViewBuilder
    private var content: some View {
        if let featured {
            switch family {
            case .systemMedium:
                MediumView(games: entry.snapshot.games)
            case .accessoryRectangular:
                RectangularView(game: featured)
            case .accessoryInline:
                Text(inlineText(featured))
            default:
                SmallView(game: featured)
            }
        } else {
            VStack(spacing: 6) {
                Image(systemName: "basketball.fill")
                    .font(.title2)
                    .foregroundStyle(WidgetTheme.scoreOrange)
                Text(entry.snapshot.hasFavorites ? "Keine anstehenden Spiele" : "Wähle in Courtside deine Lieblingsclubs")
                    .font(.caption)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
            }
        }
    }

    private func inlineText(_ game: WidgetGame) -> String {
        if let home = game.homeScore, let away = game.awayScore, game.isLive || game.isFinished {
            return "\(game.homeShortName) \(home):\(away) \(game.awayShortName)"
        }
        return "\(game.homeShortName) – \(game.awayShortName) \(game.whenText)"
    }
}

private struct SmallView: View {
    let game: WidgetGame

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text(game.isLive ? "LIVE" : game.leagueShortName)
                    .font(.caption2.weight(.heavy))
                    .foregroundStyle(game.isLive ? .white : WidgetTheme.scoreOrange)
                    .padding(.horizontal, game.isLive ? 5 : 0)
                    .background(Capsule().fill(game.isLive ? Color.red : .clear))
                Spacer()
            }
            HStack(spacing: 4) {
                TeamLogo(file: game.homeLogo, fallback: game.homeShortName)
                Spacer(minLength: 0)
                if let home = game.homeScore, let away = game.awayScore, game.isLive || game.isFinished {
                    Text("\(home):\(away)")
                        .font(WidgetTheme.score(24))
                        .monospacedDigit()
                        .foregroundStyle(WidgetTheme.scoreOrange)
                        .minimumScaleFactor(0.6)
                } else {
                    Text("vs")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white.opacity(0.6))
                }
                Spacer(minLength: 0)
                TeamLogo(file: game.awayLogo, fallback: game.awayShortName)
            }
            Text("\(game.homeShortName) – \(game.awayShortName)")
                .font(.caption.weight(.bold).width(.condensed))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(game.isLive || game.isFinished ? game.statusText : game.whenText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(game.accessibilityText)
    }
}

private struct MediumView: View {
    let games: [WidgetGame]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("MEINE SPIELE")
                .font(.caption2.weight(.heavy).width(.condensed))
                .foregroundStyle(WidgetTheme.scoreOrange)
            ForEach(games.prefix(3)) { game in
                Link(destination: game.deepLink ?? URL(fileURLWithPath: "/")) {
                    HStack(spacing: 8) {
                        TeamLogo(file: game.homeLogo, fallback: game.homeShortName, size: 24)
                        Text(game.homeShortName)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if let home = game.homeScore, let away = game.awayScore, game.isLive || game.isFinished {
                            Text("\(home):\(away)")
                                .font(WidgetTheme.score(17))
                                .monospacedDigit()
                                .foregroundStyle(game.isLive ? WidgetTheme.scoreOrange : .white)
                        } else {
                            Text(game.whenText)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                        Spacer(minLength: 4)
                        Text(game.awayShortName)
                            .lineLimit(1)
                        TeamLogo(file: game.awayLogo, fallback: game.awayShortName, size: 24)
                    }
                    .font(.subheadline.weight(.semibold).width(.condensed))
                    .foregroundStyle(.white)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(game.accessibilityText)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

private struct RectangularView: View {
    let game: WidgetGame

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(game.isLive ? "LIVE · \(game.leagueShortName)" : game.leagueShortName)
                .font(.caption2.weight(.bold))
            if let home = game.homeScore, let away = game.awayScore, game.isLive || game.isFinished {
                Text("\(game.homeShortName) \(home):\(away) \(game.awayShortName)")
                    .font(.headline)
                Text(game.statusText).font(.caption)
            } else {
                Text("\(game.homeShortName) – \(game.awayShortName)")
                    .font(.headline)
                Text(game.whenText).font(.caption)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(game.accessibilityText)
    }
}

#Preview(as: .systemSmall) {
    NextGameWidget()
} timeline: {
    NextGameEntry(date: Date(), snapshot: NextGameProvider.sample)
}
