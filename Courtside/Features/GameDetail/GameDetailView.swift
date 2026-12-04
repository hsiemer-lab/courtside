import SwiftUI
import CourtsideCore

struct GameDetailView: View {
    let gameId: String

    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @Environment(NewsStore.self) private var news
    @State private var safariLink: IdentifiedURL?
    @State private var calendarItem: CalendarDraftItem?
    @State private var liveActivities = LiveActivityManager.shared

    var body: some View {
        Group {
            if let game = repository.game(id: gameId) {
                content(game)
            } else {
                ContentUnavailableView("Spiel nicht gefunden", systemImage: "questionmark.circle")
            }
        }
        .navigationTitle("Spiel")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $safariLink) { link in
            SafariView(url: link.url)
                .ignoresSafeArea()
        }
        .sheet(item: $calendarItem) { item in
            CalendarEventEditor(draft: item.draft) { calendarItem = nil }
                .ignoresSafeArea()
        }
    }

    private func content(_ game: Game) -> some View {
        let homeName = context.teamName(game.homeClubId, fallback: game.homeTeamName)
        let awayName = context.teamName(game.awayClubId, fallback: game.awayTeamName)
        let homeClub = context.staticData.club(game.homeClubId)

        return List {
            Section {
                ScoreboardHeader(
                    game: game,
                    homeName: homeName,
                    awayName: awayName,
                    homeClub: homeClub,
                    awayClub: context.staticData.club(game.awayClubId),
                    leagueName: context.staticData.league(game.league)?.shortName
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(ClubTintedBackground(colorHex: homeClub?.primaryColorHex))
            }

            if !game.periodScores.isEmpty {
                Section("Viertel") {
                    PeriodTable(game: game, homeName: homeName, awayName: awayName)
                }
            }

            BoxScoreSections(game: game, homeName: homeName, awayName: awayName)

            if let league = context.staticData.league(game.league) {
                DemoAdBanner(league: league, placement: "Spieldetail")
            }

            ClubNewsSection(
                clubs: [game.homeClubId, game.awayClubId].compactMap { context.staticData.club($0) },
                safariLink: $safariLink
            )

            Section("Teams") {
                teamLink(clubId: game.homeClubId, name: homeName, role: "Heim")
                teamLink(clubId: game.awayClubId, name: awayName, role: "Gast")
            }

            Section("Halle") {
                switch GameVenue.resolve(game, in: context.staticData) {
                case .clubVenue(let venue):
                    VenueView(venue: venue)
                    DirectionsButton(venue: venue)
                case .differentVenue(let providerName, _):
                    VStack(alignment: .leading, spacing: 4) {
                        Text(providerName)
                            .font(.headline)
                        Label("Abweichende Spielstätte laut Datenanbieter", systemImage: "exclamationmark.triangle")
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                case .unknown:
                    Text("Keine Angaben zur Halle.")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                if let ticketURL = GamePresentation.ticketLink(for: homeClub) {
                    Button {
                        safariLink = IdentifiedURL(url: ticketURL)
                    } label: {
                        Label(homeClub?.ticketURL != nil ? "Tickets" : "Tickets (Club-Website)", systemImage: "ticket")
                    }
                }
                if !game.status.isOver {
                    Button {
                        calendarItem = CalendarDraftItem(draft: CalendarEventDraft(game: game, data: context.staticData))
                    } label: {
                        Label("In Kalender", systemImage: "calendar.badge.plus")
                    }
                }
                ShareLink(item: GamePresentation.shareText(game, data: context.staticData)) {
                    Label("Teilen", systemImage: "square.and.arrow.up")
                }
                if !game.status.isOver && BerlinTime.isSameDay(game.tipOff, Date()) && liveActivities.areActivitiesEnabled {
                    if liveActivities.isFollowing(game.id) {
                        Button(role: .destructive) {
                            liveActivities.stop(gameId: game.id)
                        } label: {
                            Label("Live-Aktivität beenden", systemImage: "stop.circle")
                        }
                    } else {
                        Button {
                            liveActivities.start(game: game, data: context.staticData)
                        } label: {
                            Label("Live verfolgen (Sperrbildschirm)", systemImage: "dot.radiowaves.left.and.right")
                        }
                    }
                }
                if let error = liveActivities.lastError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            if let message = repository.errorMessage {
                Section {
                    LoadErrorBanner(message: message) { [repository, gameId] in
                        await repository.refreshGame(id: gameId)
                    }
                }
            }

            Section {
                Text("Spieldaten vom \(BerlinTime.dateTime(game.lastUpdated)) Uhr")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if repository.isDemo {
                    DataStatusView()
                }
            }
        }
        .refreshable {
            await repository.refreshGame(id: gameId)
            if let game = repository.game(id: gameId) {
                await repository.loadBoxScore(for: game, force: game.status.isLive)
            }
        }
        .task(id: "news-\(game.id)") {
            await news.load([game.homeClubId, game.awayClubId].compactMap { context.staticData.club($0) })
        }
        // Box score: once for finished games, every minute while the game is live.
        .task(id: BoxScoreKey(id: game.id, isLive: game.status.isLive, isFinished: game.status == .finished)) {
            await repository.loadBoxScore(for: game)
            while game.status.isLive {
                do {
                    try await Task.sleep(for: .seconds(LivePollingPolicy.boxScoreInterval))
                } catch {
                    return
                }
                if let current = repository.game(id: gameId) {
                    await repository.loadBoxScore(for: current, force: true)
                }
            }
        }
    }

    private struct BoxScoreKey: Hashable {
        let id: String
        let isLive: Bool
        let isFinished: Bool
    }

    @ViewBuilder
    private func teamLink(clubId: String, name: String, role: String) -> some View {
        if context.staticData.club(clubId) != nil {
            NavigationLink(value: Route.club(clubId)) {
                LabeledContent(name, value: role)
            }
        } else {
            LabeledContent(name, value: role)
        }
    }
}

/// Scoreboard on an arena surface: logos, big condensed score, status and date.
private struct ScoreboardHeader: View {
    let game: Game
    let homeName: String
    let awayName: String
    let homeClub: Club?
    let awayClub: Club?
    let leagueName: String?

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 6) {
                if let leagueName {
                    Text(leagueName)
                }
                if let round = game.round {
                    Text("· \(round). Spieltag")
                }
            }
            .font(.caption.weight(.heavy).width(.condensed))
            .textCase(.uppercase)
            .foregroundStyle(.white.opacity(0.7))

            HStack(alignment: .center, spacing: 8) {
                teamColumn(club: homeClub, name: homeName)
                centerPiece
                    .frame(minWidth: 120)
                teamColumn(club: awayClub, name: awayName)
            }

            HStack(spacing: 6) {
                if game.status.isLive {
                    LiveBadge()
                }
                Text(GamePresentation.statusText(game))
                    .font(.subheadline.weight(.bold).width(.condensed))
                    .textCase(.uppercase)
                    .foregroundStyle(game.status.isLive ? AnyShapeStyle(Theme.scoreOrange) : AnyShapeStyle(.white.opacity(0.8)))
            }
            Text("\(BerlinTime.longDay(game.tipOff)), \(BerlinTime.time(game.tipOff)) Uhr")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
        .padding(.horizontal, 12)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    private func teamColumn(club: Club?, name: String) -> some View {
        VStack(spacing: 8) {
            ClubLogo(club: club, fallbackName: name, size: 64)
                .padding(6)
                .background(Circle().fill(.white.opacity(0.08)))
            Text(name)
                .font(.subheadline.weight(.bold).width(.condensed))
                .multilineTextAlignment(.center)
                .foregroundStyle(.white)
                .lineLimit(3)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var centerPiece: some View {
        if let home = game.homeScore, let away = game.awayScore {
            HStack(spacing: 6) {
                Text("\(home)")
                Text(":").foregroundStyle(.white.opacity(0.5))
                Text("\(away)")
            }
            .font(Theme.scoreboard(52, weight: .black))
            .monospacedDigit()
            .foregroundStyle(Theme.scoreOrange)
            .contentTransition(.numericText())
            .animation(.default, value: home + away)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
        } else {
            Text(BerlinTime.time(game.tipOff))
                .font(Theme.scoreboard(40, weight: .heavy))
                .monospacedDigit()
                .foregroundStyle(.white)
        }
    }
}

private struct PeriodTable: View {
    let game: Game
    let homeName: String
    let awayName: String

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 6) {
            GridRow {
                Text("")
                    .gridColumnAlignment(.leading)
                ForEach(game.periodScores, id: \.period) { score in
                    Text(GamePresentation.periodName(score.period))
                }
                Text("Ges.")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            GridRow {
                Text(homeName)
                    .lineLimit(1)
                    .gridColumnAlignment(.leading)
                ForEach(game.periodScores, id: \.period) { Text("\($0.home)") }
                Text(game.homeScore.map { "\($0)" } ?? "–")
                    .bold()
            }
            GridRow {
                Text(awayName)
                    .lineLimit(1)
                ForEach(game.periodScores, id: \.period) { Text("\($0.away)") }
                Text(game.awayScore.map { "\($0)" } ?? "–")
                    .bold()
            }
        }
        .monospacedDigit()
        .padding(.vertical, 4)
    }
}

#Preview {
    NavigationStack {
        GameDetailView(gameId: PreviewData.sampleGame?.id ?? "")
            .appRoutes()
    }
    .previewEnvironment()
}
