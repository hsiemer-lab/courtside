import Foundation
import SwiftUI
import UIKit
import CourtsideCore

/// Reads what the app wrote into the App Group container.
enum SharedStore {
    static var container: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedContainer.appGroup)
    }

    static func snapshot() -> WidgetSnapshot? {
        guard let url = container?.appendingPathComponent(SharedContainer.snapshotFile),
              let data = try? Data(contentsOf: url)
        else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func logo(_ file: String?) -> UIImage? {
        guard let file, let url = container?.appendingPathComponent(SharedContainer.logoFolder).appendingPathComponent(file) else { return nil }
        return UIImage(contentsOfFile: url.path)
    }
}

enum WidgetTheme {
    static let arena = Color(red: 14 / 255, green: 21 / 255, blue: 37 / 255)
    static let arenaLight = Color(red: 31 / 255, green: 45 / 255, blue: 74 / 255)
    static let scoreOrange = Color(red: 1.0, green: 0.54, blue: 0.30)

    static func color(hex: String?) -> Color? {
        guard let hex, hex.count == 7, hex.first == "#", let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        return Color(red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255, blue: Double(value & 0xFF) / 255)
    }

    static func background(_ hex: String?) -> some View {
        ZStack {
            LinearGradient(colors: [arena, arenaLight], startPoint: .top, endPoint: .bottom)
            if let color = color(hex: hex) {
                LinearGradient(colors: [color.opacity(0.55), .clear], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }

    static func score(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.condensed)
    }
}

struct TeamLogo: View {
    let file: String?
    let fallback: String
    var size: CGFloat = 34

    var body: some View {
        Group {
            if let image = SharedStore.logo(file) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Text(String(fallback.prefix(2)).uppercased())
                    .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.8))
                    .frame(width: size, height: size)
                    .background(Circle().fill(.white.opacity(0.15)))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

extension WidgetGame {
    /// e.g. "Heute 19:30", "Sa., 06.12. 19:30"
    var whenText: String {
        let time = BerlinTime.time(tipOff)
        if BerlinTime.isSameDay(tipOff, Date()) { return "Heute \(time)" }
        return "\(BerlinTime.shortDay(tipOff)) \(time)"
    }

    var deepLink: URL? {
        URL(string: "courtside://game/\(id)")
    }

    var accessibilityText: String {
        var text = "\(homeName) gegen \(awayName)"
        if let homeScore, let awayScore {
            text += ", \(homeScore) zu \(awayScore), \(statusText)"
        } else {
            text += ", \(whenText) Uhr"
        }
        return text
    }
}
