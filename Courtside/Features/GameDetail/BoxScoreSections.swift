import SwiftUI
import CourtsideCore

/// Team comparison and player statistics of a game (BBL only at the provider).
struct BoxScoreSections: View {
    let game: Game
    let homeName: String
    let awayName: String

    @Environment(GameRepository.self) private var repository
    @State private var showsHome = true

    var body: some View {
        if !game.league.hasBoxScores {
            Section {
                Text("Spieler- und Teamstatistiken liefert der Datenanbieter nur für die BBL.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } else if let box = repository.boxScores[game.id], !box.isEmpty {
            Section {
                TeamComparison(box: box, game: game, homeName: homeName, awayName: awayName)
            } header: {
                SectionTitle(title: "Teamstatistik", systemImage: "chart.bar.fill")
            }
            Section {
                Picker("Team", selection: $showsHome) {
                    Text(homeName).tag(true)
                    Text(awayName).tag(false)
                }
                .pickerStyle(.segmented)
                PlayerStatsHeader()
                ForEach(box.players(of: showsHome ? game.homeClubId : game.awayClubId)) { player in
                    PlayerStatsRow(player: player)
                }
            } header: {
                SectionTitle(title: "Spieler", systemImage: "person.3.fill")
            } footer: {
                Text(footer(box))
            }
        } else if game.status.isLive || game.status == .finished {
            Section {
                if let error = repository.statsErrors[game.id] {
                    Text("Statistik nicht verfügbar: \(error)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    HStack {
                        ProgressView()
                        Text("Statistik wird geladen …").foregroundStyle(.secondary)
                    }
                }
            } header: {
                SectionTitle(title: "Statistik", systemImage: "chart.bar.fill")
            }
        }
    }

    private func footer(_ box: BoxScore) -> String {
        var text = "Fett: Startformation. Fouls pro Spieler und ein Spielverlauf sind beim Datenanbieter nicht verfügbar."
        if game.status.isLive {
            text += " Wird während des Spiels jede Minute aktualisiert (Stand \(BerlinTime.time(box.fetchedAt)) Uhr)."
        }
        return text
    }
}

private struct TeamComparison: View {
    let box: BoxScore
    let game: Game
    let homeName: String
    let awayName: String

    var body: some View {
        let home = box.team(game.homeClubId)
        let away = box.team(game.awayClubId)
        VStack(spacing: 8) {
            HStack {
                Text(homeName).lineLimit(1)
                Spacer()
                Text(awayName).lineLimit(1)
            }
            .font(.caption.weight(.heavy).width(.condensed))
            .foregroundStyle(.secondary)
            row("Würfe", home.map { shots($0.fieldGoals) }, away.map { shots($0.fieldGoals) })
            row("Dreier", home.map { shots($0.threePointers) }, away.map { shots($0.threePointers) })
            row("Freiwürfe", home.map { shots($0.freeThrows) }, away.map { shots($0.freeThrows) })
            row("Rebounds", home.map { "\($0.rebounds)" }, away.map { "\($0.rebounds)" })
            row("Assists", home.map { "\($0.assists)" }, away.map { "\($0.assists)" })
            row("Steals", home?.steals.map(String.init(describing:)), away?.steals.map(String.init(describing:)))
            row("Ballverluste", home?.turnovers.map(String.init(describing:)), away?.turnovers.map(String.init(describing:)))
            row("Teamfouls", home?.fouls.map(String.init(describing:)), away?.fouls.map(String.init(describing:)))
        }
        .padding(.vertical, 4)
    }

    private func shots(_ line: ShotLine) -> String {
        line.percentage.map { "\(line.text) (\($0) %)" } ?? line.text
    }

    @ViewBuilder
    private func row(_ label: String, _ home: String?, _ away: String?) -> some View {
        if home != nil || away != nil {
            HStack {
                Text(home ?? "–")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(away ?? "–")
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.subheadline.monospacedDigit())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label): \(homeName) \(home ?? "keine Angabe"), \(awayName) \(away ?? "keine Angabe")")
        }
    }
}

private struct PlayerStatsHeader: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("Spieler")
            Spacer()
            column("PKT")
            column("REB")
            column("AST")
            Text("MIN").frame(width: 44, alignment: .trailing)
        }
        .font(.caption.weight(.heavy).width(.condensed))
        .foregroundStyle(.secondary)
        .accessibilityHidden(true)
    }

    private func column(_ text: String) -> some View {
        Text(text).frame(width: 34, alignment: .trailing)
    }
}

private struct PlayerStatsRow: View {
    let player: PlayerGameStats

    var body: some View {
        HStack(spacing: 6) {
            Text(player.name)
                .fontWeight(player.isStarter ? .semibold : .regular)
                .lineLimit(1)
            Spacer(minLength: 4)
            Text("\(player.points)")
                .font(Theme.scoreboard(17, weight: .heavy))
                .frame(width: 34, alignment: .trailing)
                .contentTransition(.numericText())
                .animation(.snappy, value: player.points)
            Text("\(player.rebounds)").frame(width: 34, alignment: .trailing)
            Text("\(player.assists)").frame(width: 34, alignment: .trailing)
            Text(player.minutes ?? "–")
                .frame(width: 44, alignment: .trailing)
                .foregroundStyle(.secondary)
        }
        .font(.subheadline.monospacedDigit())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(player.points) Punkte, \(player.rebounds) Rebounds, \(player.assists) Assists")
    }
}
