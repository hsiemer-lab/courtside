import SwiftUI

/// Placeholder until phase 3.
struct NearbyView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "In der Nähe",
                systemImage: "location",
                description: Text("Spiele aller Ligen im Umkreis folgen in Phase 3.")
            )
            .navigationTitle("In der Nähe")
        }
    }
}

#Preview {
    NearbyView()
}
