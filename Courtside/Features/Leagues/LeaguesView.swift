import SwiftUI
import CourtsideCore

struct LeaguesView: View {
    @Environment(\.appContext) private var context

    private var myLeagues: [League] {
        context.staticData.orderedLeagues.filter { context.preferences.selectedLeagues.contains($0.id) }
    }

    private var otherLeagues: [League] {
        context.staticData.orderedLeagues.filter { !context.preferences.selectedLeagues.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            List {
                if !myLeagues.isEmpty {
                    Section("Meine Ligen") {
                        ForEach(myLeagues) { leagueRow($0) }
                    }
                }
                if !otherLeagues.isEmpty {
                    Section("Weitere Ligen") {
                        ForEach(otherLeagues) { leagueRow($0) }
                    }
                }
            }
            .navigationTitle("Ligen")
            .appRoutes()
        }
    }

    private func leagueRow(_ league: League) -> some View {
        NavigationLink(value: Route.league(league.id)) {
            HStack(spacing: 12) {
                LeagueLogo(league: league, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(league.name)
                    Text("\(league.gender.label) · \(context.staticData.clubs(in: league.id).count) Clubs")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct LeagueDetailView: View {
    let leagueId: LeagueID

    enum Tab: String, CaseIterable, Identifiable {
        case matchday = "Spieltag"
        case table = "Tabelle"
        case clubs = "Clubs"

        var id: Self { self }
    }

    @Environment(GameRepository.self) private var repository
    @Environment(\.appContext) private var context
    @State private var tab: Tab = .matchday
    @State private var matchdayIndex: Int?

    var body: some View {
        List {
            Section {
                Picker("Ansicht", selection: $tab) {
                    ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }

            if let league = context.staticData.league(leagueId) {
                DemoAdBanner(league: league, placement: "Ligaseite")
            }

            switch tab {
            case .matchday:
                matchdaySection
            case .table:
                tableSections
            case .clubs:
                clubsSection
            }

            if let message = repository.errorMessage {
                Section {
                    LoadErrorBanner(message: message) { [repository, leagueId] in
                        await repository.refresh(leagues: [leagueId], includeToday: true)
                    }
                }
            }

            Section {
                DataStatusView()
            }
        }
        .navigationTitle(context.staticData.league(leagueId)?.shortName ?? "Liga")
        .refreshable {
            await repository.refresh(leagues: [leagueId], includeToday: true)
        }
        .task(id: leagueId) {
            await repository.refresh(leagues: [leagueId], includeToday: false)
        }
    }

    // MARK: - Matchday

    @ViewBuilder
    private var matchdaySection: some View {
        let matchdays = Matchday.group(repository.games(in: leagueId))
        if matchdays.isEmpty {
            Section {
                emptyText("Für diese Liga liefert der Datenanbieter noch keine Spiele.")
            }
        } else {
            let index = min(max(matchdayIndex ?? Matchday.currentIndex(in: matchdays) ?? 0, 0), matchdays.count - 1)
            let matchday = matchdays[index]
            Section {
                ForEach(matchday.games) { game in
                    NavigationLink(value: Route.game(game.id)) {
                        GameRow(game: game)
                    }
                }
            } header: {
                HStack {
                    Button {
                        matchdayIndex = index - 1
                    } label: {
                        Image(systemName: "chevron.left")
                    }
                    .disabled(index == 0)
                    .accessibilityLabel("Vorheriger Spieltag")
                    Spacer()
                    Text(matchday.title)
                        .font(.headline)
                        .textCase(nil)
                    Spacer()
                    Button {
                        matchdayIndex = index + 1
                    } label: {
                        Image(systemName: "chevron.right")
                    }
                    .disabled(index >= matchdays.count - 1)
                    .accessibilityLabel("Nächster Spieltag")
                }
                .buttonStyle(.borderless)
            }
        }
    }

    // MARK: - Table

    @ViewBuilder
    private var tableSections: some View {
        let rows = repository.standings[leagueId] ?? []
        if rows.isEmpty {
            Section {
                emptyText("Keine Tabelle verfügbar.")
            }
        } else {
            let stages = rows.reduce(into: [String?]()) { result, row in
                if !result.contains(row.stage) { result.append(row.stage) }
            }
            ForEach(stages, id: \.self) { stage in
                Section(stage ?? "Tabelle") {
                    StandingHeader()
                    ForEach(rows.filter { $0.stage == stage }) { row in
                        if context.staticData.club(row.clubId) != nil {
                            NavigationLink(value: Route.club(row.clubId)) { standingRow(row) }
                        } else {
                            standingRow(row)
                        }
                    }
                }
            }
        }
    }

    private func standingRow(_ row: StandingRow) -> some View {
        let club = context.staticData.club(row.clubId)
        return StandingRowView(
            row: row,
            club: club,
            name: club?.displayShortName ?? row.teamName,
            isFavorite: context.isFavorite(row.clubId)
        )
    }

    // MARK: - Clubs

    private var clubsSection: some View {
        Section {
            let clubs = context.staticData.clubs(in: leagueId).sorted { $0.name < $1.name }
            if clubs.isEmpty {
                emptyText("Für diese Liga sind noch keine Clubs hinterlegt.")
            }
            ForEach(clubs) { club in
                NavigationLink(value: Route.club(club.id)) {
                    HStack(spacing: 12) {
                        ClubLogo(club: club, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(club.name)
                            if let city = context.staticData.venue(for: club)?.city {
                                Text(city)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func emptyText(_ text: String) -> some View {
        Group {
            if repository.isLoading {
                HStack {
                    ProgressView()
                    Text("Wird geladen …")
                        .foregroundStyle(.secondary)
                }
            } else {
                Text(text)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct StandingHeader: View {
    var body: some View {
        HStack(spacing: 8) {
            Text("Pl.").frame(width: 28, alignment: .trailing)
            Text("Team").padding(.leading, 28)
            Spacer()
            Text("Sp.").frame(width: 28, alignment: .trailing)
            Text("S:N").frame(width: 48, alignment: .trailing)
            Text("+/−").frame(width: 48, alignment: .trailing)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }
}

private struct StandingRowView: View {
    let row: StandingRow
    let club: Club?
    let name: String
    let isFavorite: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text("\(row.position)").frame(width: 28, alignment: .trailing)
            ClubLogo(club: club, fallbackName: name, size: 20)
            Text(name)
                .lineLimit(1)
                .fontWeight(isFavorite ? .semibold : .regular)
            Spacer(minLength: 4)
            Text("\(row.played)").frame(width: 28, alignment: .trailing)
            Text("\(row.wins):\(row.losses)").frame(width: 48, alignment: .trailing)
            Text(row.pointDifference > 0 ? "+\(row.pointDifference)" : "\(row.pointDifference)")
                .frame(width: 48, alignment: .trailing)
        }
        .font(.subheadline)
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Platz \(row.position), \(name), \(row.played) Spiele, \(row.wins) Siege, \(row.losses) Niederlagen, Korbdifferenz \(row.pointDifference)")
    }
}

#Preview("Ligen") {
    LeaguesView()
        .previewEnvironment()
}

#Preview("Liga") {
    NavigationStack {
        LeagueDetailView(leagueId: .bbl)
            .appRoutes()
    }
    .previewEnvironment()
}
