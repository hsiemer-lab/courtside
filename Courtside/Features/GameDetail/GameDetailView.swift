import SwiftUI
import CourtsideCore

struct GameDetailView: View {
    let gameId: String

    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @State private var safariLink: IdentifiedURL?
    @State private var calendarItem: CalendarDraftItem?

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
                GameHeader(
                    game: game,
                    homeName: homeName,
                    awayName: awayName,
                    homeClub: homeClub,
                    awayClub: context.staticData.club(game.awayClubId),
                    leagueName: context.staticData.league(game.league)?.shortName
                )
            }

            if !game.periodScores.isEmpty {
                Section("Viertel") {
                    PeriodTable(game: game, homeName: homeName, awayName: awayName)
                }
            }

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
        }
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

private struct GameHeader: View {
    let game: Game
    let homeName: String
    let awayName: String
    let homeClub: Club?
    let awayClub: Club?
    let leagueName: String?

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                if let leagueName {
                    Text(leagueName)
                }
                if let round = game.round {
                    Text("· \(round). Spieltag")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            HStack(alignment: .center, spacing: 8) {
                teamColumn(club: homeClub, name: homeName)
                centerPiece
                    .frame(minWidth: 110)
                teamColumn(club: awayClub, name: awayName)
            }

            HStack(spacing: 6) {
                if game.status.isLive {
                    LiveBadge()
                }
                Text(GamePresentation.statusText(game))
                    .font(.subheadline)
                    .foregroundStyle(game.status.isLive ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
            }
            Text("\(BerlinTime.longDay(game.tipOff)), \(BerlinTime.time(game.tipOff)) Uhr")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }

    private func teamColumn(club: Club?, name: String) -> some View {
        VStack(spacing: 6) {
            ClubLogo(club: club, fallbackName: name, size: 64)
            Text(name)
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var centerPiece: some View {
        if let home = game.homeScore, let away = game.awayScore {
            Text("\(home) : \(away)")
                .font(.system(.largeTitle, design: .rounded).weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.default, value: home + away)
        } else {
            Text(BerlinTime.time(game.tipOff))
                .font(.system(.title, design: .rounded).weight(.semibold))
                .monospacedDigit()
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
