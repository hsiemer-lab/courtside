import SwiftUI

/// Placeholder until phase 2.
struct LeaguesView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Ligen",
                systemImage: "list.number",
                description: Text("Spieltage und Tabellen folgen in Phase 2.")
            )
            .navigationTitle("Ligen")
        }
    }
}

#Preview {
    LeaguesView()
}
