import SwiftUI
import CourtsideCore

/// "Stand: …" footer showing when data was last loaded, and a hint in demo mode.
struct DataStatusView: View {
    @Environment(GameRepository.self) private var repository

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if repository.isDemo {
                Label("Demo-Daten – keine echten Spiele", systemImage: "theatermasks")
                    .foregroundStyle(.orange)
            }
            if let last = repository.lastSuccess {
                Text("Stand: \(BerlinTime.dateTime(last)) Uhr")
            } else if repository.isLoading {
                Text("Daten werden geladen …")
            } else {
                Text("Noch keine Daten geladen")
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Visible error with a retry button ("nie stilles Scheitern").
struct LoadErrorBanner: View {
    let message: String
    let retry: @MainActor @Sendable () async -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Daten konnten nicht geladen werden", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.bold())
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Button("Erneut versuchen") {
                Task { await retry() }
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical, 4)
    }
}

/// URL wrapper for `.sheet(item:)`.
struct IdentifiedURL: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

#Preview {
    List {
        LoadErrorBanner(message: "Keine Verbindung zum Datenanbieter.") {}
        DataStatusView()
    }
    .previewEnvironment()
}
