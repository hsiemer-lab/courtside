import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A news headline with teaser. Only title, teaser (max. 200 characters from the feed),
/// image URL and link are kept – never the full article.
public struct NewsItem: Identifiable, Codable, Sendable, Hashable {
    public let id: String
    /// Clubs whose feed contained the item (a feed can be shared, e.g. men's and women's team).
    public let clubIds: Set<String>
    public let league: LeagueID?
    public let title: String
    public let teaser: String?
    public let imageURL: URL?
    public let url: URL
    public let published: Date
    public let source: String

    public init(
        id: String, clubIds: Set<String>, league: LeagueID?, title: String, teaser: String?,
        imageURL: URL?, url: URL, published: Date, source: String
    ) {
        self.id = id
        self.clubIds = clubIds
        self.league = league
        self.title = title
        self.teaser = teaser
        self.imageURL = imageURL
        self.url = url
        self.published = published
        self.source = source
    }
}

/// Raw entry of an RSS or Atom feed.
public struct FeedEntry: Equatable, Sendable {
    public var title: String
    public var link: URL?
    public var summary: String?
    public var imageURL: URL?
    public var published: Date?
}

public enum FeedParserError: Error, Equatable, Sendable {
    case invalidXML(String)
    case notAFeed
}

/// Parses RSS 2.0 and Atom feeds.
public enum FeedParser {
    public static func parse(_ data: Data) throws -> [FeedEntry] {
        let delegate = Delegate()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.delegate = delegate
        guard parser.parse() else {
            throw FeedParserError.invalidXML(parser.parserError.map { String(describing: $0) } ?? "unknown")
        }
        guard delegate.isFeed else { throw FeedParserError.notAFeed }
        return delegate.entries
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var entries: [FeedEntry] = []
        var isFeed = false
        private var current: FeedEntry?
        private var text = ""
        private var summaryFromContent: String?

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes: [String: String] = [:]) {
            let name = elementName.lowercased()
            text = ""
            switch name {
            case "rss", "feed", "rdf:rdf":
                isFeed = true
            case "item", "entry":
                current = FeedEntry(title: "")
                summaryFromContent = nil
            case "link":
                // Atom: <link rel="alternate" href="…"/>
                if current != nil, let href = attributes["href"], (attributes["rel"] ?? "alternate") == "alternate" {
                    current?.link = URL(string: href.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            case "enclosure":
                if let url = attributes["url"], (attributes["type"] ?? "image").hasPrefix("image") {
                    setImage(url)
                }
            case "media:content", "media:thumbnail":
                if let url = attributes["url"], (attributes["medium"] ?? attributes["type"] ?? "image").hasPrefix("image") {
                    setImage(url)
                }
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            text += string
        }

        func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
            text += String(decoding: CDATABlock, as: UTF8.self)
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            let name = elementName.lowercased()
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            defer { text = "" }
            guard current != nil else { return }
            switch name {
            case "title":
                current?.title = FeedText.plain(value)
            case "link":
                if current?.link == nil, !value.isEmpty { current?.link = URL(string: value) }
            case "description", "summary":
                if current?.summary == nil { current?.summary = value }
                imageFromHTML(value)
            case "content:encoded", "content":
                summaryFromContent = value
                imageFromHTML(value)
            case "pubdate", "published", "dc:date", "updated":
                if current?.published == nil || name == "pubdate" || name == "published" {
                    current?.published = FeedDate.parse(value) ?? current?.published
                }
            case "item", "entry":
                if var entry = current {
                    if entry.summary == nil || entry.summary?.isEmpty == true { entry.summary = summaryFromContent }
                    entries.append(entry)
                }
                current = nil
            default:
                break
            }
        }

        private func setImage(_ string: String) {
            if current?.imageURL == nil, let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)) {
                current?.imageURL = url
            }
        }

        private func imageFromHTML(_ html: String) {
            guard current?.imageURL == nil,
                  let range = html.range(of: #"<img[^>]+src=["']([^"']+)["']"#, options: [.regularExpression, .caseInsensitive])
            else { return }
            let tag = String(html[range])
            if let srcRange = tag.range(of: #"src=["']([^"']+)"#, options: .regularExpression) {
                let src = tag[srcRange].dropFirst(5)
                setImage(FeedText.decodeEntities(String(src)))
            }
        }
    }
}

/// Plain text helpers for feed content.
public enum FeedText {
    public static let teaserLength = 200

    /// HTML → plain text: tags removed, entities decoded, whitespace collapsed.
    public static func plain(_ html: String) -> String {
        var text = html.replacingOccurrences(of: #"<br\s*/?>|</p>"#, with: " ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        text = decodeEntities(text)
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Teaser of at most 200 characters, without WordPress footers like
    /// "Der Beitrag … erschien zuerst auf …" or "[…]".
    public static func teaser(_ html: String?) -> String? {
        guard let html else { return nil }
        var text = plain(html)
        for marker in ["Der Beitrag ", "The post "] {
            if let range = text.range(of: marker, options: .backwards),
               text[range.lowerBound...].contains("erschien zuerst auf") || text[range.lowerBound...].contains("appeared first on") {
                text = String(text[..<range.lowerBound])
            }
        }
        text = text.replacingOccurrences(of: #"\s*\[(…|\.\.\.|&hellip;)\]\s*$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        guard text.count > teaserLength else { return text }
        let cut = text.prefix(teaserLength - 1)
        let trimmed = cut.lastIndex(of: " ").map { String(cut[..<$0]) } ?? String(cut)
        return trimmed.trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-–")) + "…"
    }

    static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "hellip": "…", "ndash": "–", "mdash": "—", "lsquo": "‘", "rsquo": "’", "sbquo": "‚",
        "ldquo": "“", "rdquo": "”", "bdquo": "„", "laquo": "«", "raquo": "»", "euro": "€",
        "auml": "ä", "ouml": "ö", "uuml": "ü", "Auml": "Ä", "Ouml": "Ö", "Uuml": "Ü", "szlig": "ß",
        "eacute": "é", "egrave": "è", "aacute": "á", "copy": "©", "reg": "®", "deg": "°"
    ]

    public static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "&", let semicolon = text[index...].prefix(12).firstIndex(of: ";") {
                let name = String(text[text.index(after: index)..<semicolon])
                if let decoded = decode(name) {
                    result += decoded
                    index = text.index(after: semicolon)
                    continue
                }
            }
            result.append(text[index])
            index = text.index(after: index)
        }
        return result
    }

    private static func decode(_ name: String) -> String? {
        if name.hasPrefix("#x") || name.hasPrefix("#X") {
            return UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        if name.hasPrefix("#") {
            return UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return namedEntities[name]
    }
}

enum FeedDate {
    static func parse(_ string: String) -> Date? {
        let value = string.trimmingCharacters(in: .whitespacesAndNewlines)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: value) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: value) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz",
                       "dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm Z", "yyyy-MM-dd HH:mm:ss"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: value) { return date }
        }
        return nil
    }
}

/// Result of loading several feeds: items plus the feeds that failed.
public struct NewsFetchResult: Sendable {
    public var items: [NewsItem]
    /// Club ID → error description.
    public var failures: [String: String]

    public init(items: [NewsItem] = [], failures: [String: String] = [:]) {
        self.items = items
        self.failures = failures
    }
}

public protocol NewsProvider: Sendable {
    func news(for clubs: [Club]) async -> NewsFetchResult
}

public enum NewsAggregator {
    public static let maxAge: TimeInterval = 30 * 24 * 60 * 60

    /// Converts entries of a club's feed into news items (entries without link or title are dropped).
    public static func items(from entries: [FeedEntry], club: Club, now: Date) -> [NewsItem] {
        entries.compactMap { entry in
            guard let url = entry.link, !entry.title.isEmpty else { return nil }
            let source = club.newsFeedURL?.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? club.name
            return NewsItem(
                id: normalizedKey(url), clubIds: [club.id], league: club.league, title: entry.title,
                teaser: FeedText.teaser(entry.summary), imageURL: entry.imageURL, url: url,
                published: entry.published ?? now, source: source
            )
        }
    }

    /// Removes duplicates by URL (merging the clubs), drops items older than 30 days or from
    /// the future, newest first.
    public static func merge(_ items: [NewsItem], now: Date) -> [NewsItem] {
        var byKey: [String: NewsItem] = [:]
        for item in items {
            if let existing = byKey[item.id] {
                byKey[item.id] = NewsItem(
                    id: existing.id, clubIds: existing.clubIds.union(item.clubIds), league: existing.league,
                    title: existing.title, teaser: existing.teaser ?? item.teaser, imageURL: existing.imageURL ?? item.imageURL,
                    url: existing.url, published: existing.published, source: existing.source
                )
            } else {
                byKey[item.id] = item
            }
        }
        return byKey.values
            .filter { now.timeIntervalSince($0.published) <= maxAge && $0.published <= now.addingTimeInterval(86400) }
            .sorted { $0.published == $1.published ? $0.id < $1.id : $0.published > $1.published }
    }

    /// "https://www.Club.de/news/x/?utm=1" → "club.de/news/x"
    public static func normalizedKey(_ url: URL) -> String {
        var host = url.host?.lowercased() ?? ""
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var path = url.path
        while path.hasSuffix("/") { path.removeLast() }
        return host + path
    }
}

/// Loads the RSS/Atom feeds of the clubs in parallel.
public struct FeedNewsProvider: NewsProvider {
    private let http: any HTTPClient
    private let now: @Sendable () -> Date

    public init(http: any HTTPClient = URLSessionHTTPClient(timeout: 15), now: @escaping @Sendable () -> Date = { Date() }) {
        self.http = http
        self.now = now
    }

    public func news(for clubs: [Club]) async -> NewsFetchResult {
        let withFeed = clubs.filter { $0.newsFeedURL != nil }
        let http = self.http
        let now = self.now()
        return await withTaskGroup(of: (String, Result<[NewsItem], FeedLoadError>).self) { group in
            for club in withFeed {
                group.addTask {
                    (club.id, await Self.load(club, http: http, now: now))
                }
            }
            var result = NewsFetchResult()
            var all: [NewsItem] = []
            for await (clubId, outcome) in group {
                switch outcome {
                case .success(let items): all += items
                case .failure(let error): result.failures[clubId] = error.message
                }
            }
            result.items = NewsAggregator.merge(all, now: now)
            return result
        }
    }

    struct FeedLoadError: Error {
        let message: String
    }

    static func load(_ club: Club, http: any HTTPClient, now: Date) async -> Result<[NewsItem], FeedLoadError> {
        guard let url = club.newsFeedURL else { return .success([]) }
        do {
            let (data, status) = try await http.get(url, headers: [
                "User-Agent": "Courtside/0.1 (iPhone; private app)",
                "Accept": "application/rss+xml, application/atom+xml, application/xml, text/xml"
            ])
            guard (200..<300).contains(status) else { return .failure(FeedLoadError(message: "HTTP \(status)")) }
            let entries = try FeedParser.parse(data)
            return .success(NewsAggregator.items(from: entries, club: club, now: now))
        } catch is FeedParserError {
            return .failure(FeedLoadError(message: "kein gültiger Feed"))
        } catch {
            return .failure(FeedLoadError(message: error.localizedDescription))
        }
    }
}
