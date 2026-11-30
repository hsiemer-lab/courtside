import SwiftUI

/// Placeholder until phase 5.
struct NewsView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "News",
                systemImage: "newspaper",
                description: Text("Meldungen deiner Clubs und Ligen folgen in Phase 5.")
            )
            .navigationTitle("News")
        }
    }
}

#Preview {
    NewsView()
}
