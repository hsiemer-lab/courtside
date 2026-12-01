import SwiftUI
import CourtsideCore

/// News of the favorite clubs or of all clubs in the selected leagues.
struct NewsView: View {
    enum Scope: String, CaseIterable, Identifiable {
        case favorites = "Meine Clubs"
        case leagues = "Meine Ligen"

        var id: Self { self }
    }

    @Environment(NewsStore.self) private var news
    @Environment(\.appContext) private var context
    @State private var scope: Scope = .favorites
    @State private var safariLink: IdentifiedURL?

    private var clubs: [Club] {
        switch scope {
        case .favorites:
            context.staticData.clubs.filter { context.preferences.favoriteClubIds.contains($0.id) }
        case .leagues:
            context.staticData.clubs.filter { context.preferences.selectedLeagues.contains($0.league) }
        }
    }

    var body: some View {
        let clubs = self.clubs
        let items = news.items(for: Set(clubs.map(\.id)))
        let withoutFeed = clubs.filter { $0.newsFeedURL == nil }.sorted { $0.name < $1.name }
        let failed = clubs.filter { news.failures[$0.id] != nil }

        NavigationStack {
            List {
                Section {
                    Picker("Auswahl", selection: $scope) {
                        ForEach(Scope.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if clubs.isEmpty {
                    Section {
                        Text("Wähle unter Einstellungen deine Clubs und Ligen aus.")
                            .foregroundStyle(.secondary)
                    }
                } else if items.isEmpty {
                    Section {
                        if news.isLoading {
                            HStack {
                                ProgressView()
                                Text("Meldungen werden geladen …").foregroundStyle(.secondary)
                            }
                        } else {
                            Text("Keine Meldungen der letzten 30 Tage.")
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if !items.isEmpty {
                    Section {
                        ForEach(items) { item in
                            Button {
                                safariLink = IdentifiedURL(url: item.url)
                            } label: {
                                NewsRow(item: item)
                            }
                            .buttonStyle(.plain)
                        }
                    } header: {
                        SectionTitle(title: "Aktuell", systemImage: "newspaper.fill")
                    } footer: {
                        Text("Überschriften und Teaser aus den Feeds der Clubs. Antippen öffnet den Originalartikel.")
                    }
                }

                if !withoutFeed.isEmpty {
                    Section {
                        ForEach(withoutFeed) { club in
                            if let website = club.website {
                                Button {
                                    safariLink = IdentifiedURL(url: website)
                                } label: {
                                    HStack(spacing: 12) {
                                        ClubLogo(club: club, size: 28)
                                        Text(club.name).foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: "safari").foregroundStyle(.tint)
                                    }
                                }
                                .accessibilityLabel("News auf der Website von \(club.name)")
                            }
                        }
                    } header: {
                        Text("News auf der Club-Website")
                    } footer: {
                        Text("Diese Clubs bieten keinen News-Feed an.")
                    }
                }

                if !failed.isEmpty {
                    Section {
                        ForEach(failed) { club in
                            LabeledContent(club.name, value: news.failures[club.id] ?? "")
                                .font(.footnote)
                        }
                    } header: {
                        Text("Nicht geladen")
                    }
                }
            }
            .navigationTitle("News")
            .refreshable {
                await news.load(clubs, force: true)
            }
            .task(id: scope) {
                await news.load(clubs)
            }
            .sheet(item: $safariLink) { link in
                SafariView(url: link.url).ignoresSafeArea()
            }
        }
    }
}

struct NewsRow: View {
    let item: NewsItem

    @Environment(\.appContext) private var context

    private var club: Club? {
        item.clubIds.sorted().first.flatMap { context.staticData.club($0) }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    ClubLogo(club: club, fallbackName: item.source, size: 18)
                    Text("\(club?.name ?? item.source) · \(RelativeTime.text(item.published))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(item.title)
                    .font(.headline)
                    .lineLimit(3)
                if let teaser = item.teaser {
                    Text(teaser)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
            Spacer(minLength: 0)
            if let imageURL = item.imageURL {
                AsyncImage(url: imageURL) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Rectangle().fill(.quaternary)
                    }
                }
                .frame(width: 76, height: 76)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Öffnet den Artikel")
    }
}

/// News of one or two clubs, for the game detail and the club page.
struct ClubNewsSection: View {
    let clubs: [Club]
    var limit = 5
    @Binding var safariLink: IdentifiedURL?

    @Environment(NewsStore.self) private var news

    var body: some View {
        let items = Array(news.items(for: Set(clubs.map(\.id))).prefix(limit))
        Section {
            if items.isEmpty {
                if news.isLoading {
                    HStack {
                        ProgressView()
                        Text("Meldungen werden geladen …").foregroundStyle(.secondary)
                    }
                } else if clubs.contains(where: { $0.newsFeedURL != nil }) {
                    Text("Keine Meldungen der letzten 30 Tage.")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(items) { item in
                Button {
                    safariLink = IdentifiedURL(url: item.url)
                } label: {
                    NewsRow(item: item)
                }
                .buttonStyle(.plain)
            }
            ForEach(clubs.filter { $0.newsFeedURL == nil }) { club in
                if let website = club.website {
                    Button {
                        safariLink = IdentifiedURL(url: website)
                    } label: {
                        Label("News auf der Website von \(club.name)", systemImage: "safari")
                    }
                }
            }
        } header: {
            SectionTitle(title: "News", systemImage: "newspaper.fill")
        }
    }
}

#Preview {
    NewsView()
        .previewEnvironment()
}
