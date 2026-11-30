import SwiftUI
import CoreLocation

struct LocationStep: View {
    @State private var permission = LocationPermission()

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "location.circle.fill")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Spiele in deiner Nähe")
                    .font(.title2.bold())
                Text("Courtside kann dir alle Spiele im Umkreis deines aktuellen Standorts zeigen – praktisch, wenn du unterwegs bist. Die Freigabe ist optional: Ohne sie suchst du einfach einen Ort aus, zum Beispiel das Ziel deiner nächsten Reise.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                statusView
                    .padding(.top, 8)
            }
            .padding()
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch permission.status {
        case .notDetermined:
            Button("Standort freigeben") { permission.request() }
                .buttonStyle(.borderedProminent)
        case .authorizedWhenInUse, .authorizedAlways:
            Label("Standort ist freigegeben", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .denied, .restricted:
            Text("Der Standort ist nicht freigegeben. Du kannst das jederzeit in den iOS-Einstellungen unter Courtside ändern.")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        @unknown default:
            EmptyView()
        }
    }
}

#Preview {
    LocationStep()
}
