import SwiftUI
import UIKit
import CourtsideCore

/// Club logo from the asset catalog, or a neutral badge with the club's initials.
/// Logos are decorative: the name is always shown next to them.
struct ClubLogo: View {
    let club: Club?
    var fallbackName: String = ""
    var size: CGFloat = 28

    var body: some View {
        LogoImage(assetName: club?.logoAsset, initialsSource: club?.name ?? fallbackName, size: size)
    }
}

struct LeagueLogo: View {
    let league: League
    var size: CGFloat = 40

    var body: some View {
        LogoImage(assetName: league.logoAsset, initialsSource: league.shortName, size: size)
    }
}

private struct LogoImage: View {
    let assetName: String?
    let initialsSource: String
    let size: CGFloat

    var body: some View {
        Group {
            if let assetName, UIImage(named: assetName) != nil {
                Image(assetName)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            } else {
                Text(initials)
                    .font(.system(size: size * 0.36, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
                    .background(Circle().fill(.quaternary))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var initials: String {
        let words = initialsSource
            .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .filter { $0.first?.isUppercase == true || $0.first?.isNumber == true }
        let source = words.isEmpty ? initialsSource.split(separator: " ") : words
        return String(source.prefix(2).compactMap(\.first)).uppercased()
    }
}

#Preview {
    HStack(spacing: 16) {
        ForEach(PreviewData.staticData.clubs.prefix(3)) { ClubLogo(club: $0, size: 44) }
        LeagueLogo(league: PreviewData.staticData.leagues[0], size: 44)
    }
    .padding()
}
