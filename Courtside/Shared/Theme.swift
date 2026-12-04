import SwiftUI
import UIKit

/// Courtside design: dark arena surfaces, basketball orange, scoreboard typography and
/// court lines as a subtle pattern.
enum Theme {
    /// Arena navy, used for scoreboard and hero surfaces in light and dark mode.
    static let arena = Color(red: 14 / 255, green: 21 / 255, blue: 37 / 255)
    static let arenaLight = Color(red: 31 / 255, green: 45 / 255, blue: 74 / 255)
    /// Orange for text on arena surfaces (contrast ≥ 7:1 on `arena`).
    static let scoreOrange = Color(red: 1.0, green: 0.54, blue: 0.30)
    static let hardwood = Color(red: 0.85, green: 0.63, blue: 0.40)

    /// Condensed heavy type like a scoreboard. Scales with the user's text size (Dynamic Type).
    static func scoreboard(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        let scaled = UIFontMetrics(forTextStyle: .body).scaledValue(for: size)
        return Font(UIFont.systemFont(ofSize: scaled, weight: uiWeight(weight), width: .condensed))
    }

    private static func uiWeight(_ weight: Font.Weight) -> UIFont.Weight {
        switch weight {
        case .black: .black
        case .heavy: .heavy
        case .bold: .bold
        case .semibold: .semibold
        case .medium: .medium
        case .light: .light
        default: .regular
        }
    }

    /// Navigation bar titles in the same condensed style.
    @MainActor
    static func applyNavigationBarAppearance() {
        let appearance = UINavigationBar.appearance()
        appearance.largeTitleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 34, weight: .heavy, width: .condensed)
        ]
        appearance.titleTextAttributes = [
            .font: UIFont.systemFont(ofSize: 18, weight: .bold, width: .condensed)
        ]
    }
}

extension Color {
    /// "#RRGGBB" → Color; nil for anything else.
    init?(hex: String?) {
        guard let hex, hex.count == 7, hex.first == "#", let value = UInt32(hex.dropFirst(), radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}

/// Arena surface tinted with a club colour from the top.
struct ClubTintedBackground: View {
    let colorHex: String?

    var body: some View {
        ZStack {
            ArenaBackground()
            if let color = Color(hex: colorHex) {
                LinearGradient(colors: [color.opacity(0.6), color.opacity(0.15), .clear], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

/// Half-court lines (sideline view of a full court) drawn into any rectangle.
struct CourtLines: View {
    var color: Color = .white
    var lineWidth: CGFloat = 1.5

    var body: some View {
        let color = self.color
        let lineWidth = self.lineWidth
        return Canvas { context, size in
            let inset = lineWidth
            let rect = CGRect(x: inset, y: inset, width: size.width - 2 * inset, height: size.height - 2 * inset)
            var path = Path()
            path.addRect(rect)
            // Centre line and circle.
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            let circle = rect.height * 0.18
            path.addEllipse(in: CGRect(x: rect.midX - circle, y: rect.midY - circle, width: 2 * circle, height: 2 * circle))
            // Keys, free-throw circles and three-point arcs at both ends.
            let keyWidth = rect.width * 0.19
            let keyHeight = rect.height * 0.34
            let arcRadius = rect.height * 0.47
            for side in [CGFloat(0), 1] {
                let baseX = side == 0 ? rect.minX : rect.maxX
                let direction: CGFloat = side == 0 ? 1 : -1
                let keyX = side == 0 ? baseX : baseX - keyWidth
                path.addRect(CGRect(x: keyX, y: rect.midY - keyHeight / 2, width: keyWidth, height: keyHeight))
                let ftCenter = CGPoint(x: baseX + direction * keyWidth, y: rect.midY)
                path.addEllipse(in: CGRect(x: ftCenter.x - keyHeight / 2, y: ftCenter.y - keyHeight / 2, width: keyHeight, height: keyHeight))
                let basket = CGPoint(x: baseX + direction * rect.width * 0.05, y: rect.midY)
                path.addArc(center: basket, radius: arcRadius,
                            startAngle: .degrees(side == 0 ? -75 : 105), endAngle: .degrees(side == 0 ? 75 : 255),
                            clockwise: false)
            }
            context.stroke(path, with: .color(color), lineWidth: lineWidth)
        }
        .accessibilityHidden(true)
    }
}

/// Dark arena surface with court lines.
struct ArenaBackground: View {
    var lineOpacity = 0.10

    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.arena, Theme.arenaLight], startPoint: .top, endPoint: .bottom)
            CourtLines(color: .white.opacity(lineOpacity), lineWidth: 1.5)
                .padding(10)
        }
    }
}

/// App mark plus "COURTSIDE" wordmark.
struct CourtsideWordmark: View {
    var size: CGFloat = 28
    var color: Color = .primary

    var body: some View {
        HStack(spacing: size * 0.3) {
            Image("AppLogo")
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
            Text("COURTSIDE")
                .font(.system(size: size * 0.8, weight: .black).width(.condensed))
                .italic()
                .foregroundStyle(color)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Courtside")
    }
}

/// Section header in scoreboard style with an orange symbol.
struct SectionTitle: View {
    let title: String
    let systemImage: String
    var color: Color = .accentColor

    var body: some View {
        Label {
            Text(title)
                .font(.subheadline.weight(.heavy).width(.condensed))
                .foregroundStyle(.primary)
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(color)
        }
        .textCase(.uppercase)
    }
}

#Preview {
    VStack(spacing: 20) {
        CourtsideWordmark(size: 36, color: .white)
        SectionTitle(title: "Heute", systemImage: "calendar")
    }
    .padding(30)
    .frame(maxWidth: .infinity)
    .background(ArenaBackground())
}
