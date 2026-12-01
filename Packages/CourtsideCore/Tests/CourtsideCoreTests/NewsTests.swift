import Foundation
import Testing
@testable import CourtsideCore

struct FeedParserTests {
    @Test func parsesWordPressRSS() throws {
        let entries = try FeedParser.parse(loadFixture("feed-wordpress", ext: "xml"))
        #expect(entries.count == 4)
        let first = entries[0]
        #expect(first.title == "Heimsieg gegen Musterstadt – 89:77")
        #expect(first.link?.absoluteString == "https://www.beispielclub.example/news/heimsieg/?utm_source=rss")
        #expect(first.imageURL?.absoluteString == "https://www.beispielclub.example/wp-content/uploads/heimsieg.jpg")
        #expect(first.published == Date(timeIntervalSince1970: 1_795_986_900))
        #expect(entries[1].imageURL?.host == "cdn.example")
    }

    @Test func parsesAtom() throws {
        let entries = try FeedParser.parse(loadFixture("feed-atom", ext: "xml"))
        #expect(entries.count == 1)
        let entry = entries[0]
        #expect(entry.title == "Spieltag 12 im Überblick")
        #expect(entry.link?.absoluteString == "https://liga.example/spieltag-12")
        #expect(entry.imageURL?.absoluteString == "https://liga.example/thumb.jpg")
        #expect(entry.published == ISO8601DateFormatter().date(from: "2026-11-30T07:30:00Z"))
        #expect(FeedText.teaser(entry.summary) == "Alle Ergebnisse und Stimmen.")
    }

    @Test func rejectsNonFeeds() {
        #expect(throws: FeedParserError.self) { try FeedParser.parse(Data("<html><body>Hallo</body></html>".utf8)) }
        #expect(throws: FeedParserError.self) { try FeedParser.parse(Data("kein xml <<".utf8)) }
    }
}

struct FeedTextTests {
    @Test func teaserRemovesHTMLFootersAndLimitsLength() throws {
        let entries = try FeedParser.parse(loadFixture("feed-wordpress", ext: "xml"))
        #expect(FeedText.teaser(entries[0].summary) == "Die Baskets gewinnen vor 3.000 Zuschauern deutlich & bleiben oben dran.")
        let long = try #require(FeedText.teaser(entries[1].summary))
        #expect(long.count <= 200)
        #expect(long.hasSuffix("…"))
        #expect(!long.contains("[…]"))
        #expect(FeedText.teaser("   ") == nil)
        #expect(FeedText.teaser(nil) == nil)
    }

    @Test func decodesEntities() {
        #expect(FeedText.decodeEntities("Gie&szlig;en &#8211; K&ouml;ln &#x2013; &bdquo;Top&ldquo; &amp;amp;") == "Gießen – Köln – „Top“ &amp;")
        #expect(FeedText.decodeEntities("A & B") == "A & B")
        #expect(FeedText.plain("<p>Eins<br/>Zwei</p>\n\n  Drei") == "Eins Zwei Drei")
    }
}

struct NewsAggregatorTests {
    let now = GameFactory.now  // 2026-11-28 12:00 Berlin
    let club = Club(id: "c1", name: "Club 1", league: .proA, venueId: "v", newsFeedURL: URL(string: "https://www.beispielclub.example/feed/"))
    let sister = Club(id: "c2", name: "Club 1 Damen", league: .dbbl1, venueId: "v", newsFeedURL: URL(string: "https://www.beispielclub.example/feed/"))

    @Test func buildsItemsAndDropsOldAndUntitled() throws {
        let entries = try FeedParser.parse(loadFixture("feed-wordpress", ext: "xml"))
        let later = now + 3 * 86400  // 2026-12-01
        let items = NewsAggregator.merge(NewsAggregator.items(from: entries, club: club, now: later), now: later)
        #expect(items.map(\.title) == ["Heimsieg gegen Musterstadt – 89:77", "Kaderupdate: Neuer Center kommt"])
        #expect(items[0].source == "beispielclub.example")
        #expect(items[0].clubIds == ["c1"])
        #expect(items[0].league == .proA)
        #expect(items[0].id == "beispielclub.example/news/heimsieg")
    }

    @Test func sharedFeedMergesClubs() throws {
        let entries = try FeedParser.parse(loadFixture("feed-wordpress", ext: "xml"))
        let later = now + 3 * 86400
        let all = NewsAggregator.items(from: entries, club: club, now: later) + NewsAggregator.items(from: entries, club: sister, now: later)
        let merged = NewsAggregator.merge(all, now: later)
        #expect(merged.count == 2)
        #expect(merged.allSatisfy { $0.clubIds == ["c1", "c2"] })
    }

    @Test func normalizedKeyIgnoresWWWQueryAndSlash() throws {
        let a = try #require(URL(string: "https://www.Club.de/news/x/?utm=1"))
        let b = try #require(URL(string: "http://club.de/news/x"))
        #expect(NewsAggregator.normalizedKey(a) == NewsAggregator.normalizedKey(b))
    }

    @Test func providerLoadsFeedsInParallelAndReportsFailures() async throws {
        let noFeed = Club(id: "c3", name: "Ohne Feed", league: .proA, venueId: "v")
        let broken = Club(id: "c4", name: "Kaputt", league: .proA, venueId: "v", newsFeedURL: URL(string: "https://kaputt.example/feed/"))
        let html = Club(id: "c5", name: "HTML", league: .proA, venueId: "v", newsFeedURL: URL(string: "https://html.example/feed/"))
        let http = StubHTTPClient { url in
            switch url.host {
            case "kaputt.example": return (Data(), 404)
            case "html.example": return (Data("<html><body>Kein Feed</body></html>".utf8), 200)
            default: return (try loadFixture("feed-wordpress", ext: "xml"), 200)
            }
        }
        let later = now + 3 * 86400
        let result = await FeedNewsProvider(http: http, now: { later }).news(for: [club, noFeed, broken, html])
        #expect(result.items.count == 2)
        #expect(result.failures == ["c4": "HTTP 404", "c5": "kein gültiger Feed"])
        #expect(http.recorder.recordedURLs.count == 3)
    }
}
