import SwiftUI
import SwiftData
import CourtsideCore

/// Onboarding on first launch (leagues, clubs, location) and, from the settings, editing of
/// leagues and clubs.
struct OnboardingView: View {
    enum Mode {
        case firstRun
        case edit
    }

    let mode: Mode
    let notice: String?

    @State private var model: OnboardingModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    init(staticData: StaticData, preferences: UserPreferences, mode: Mode, notice: String? = nil) {
        self.mode = mode
        self.notice = notice
        _model = State(initialValue: OnboardingModel(
            staticData: staticData,
            preferences: preferences,
            includesLocationStep: mode == .firstRun
        ))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let notice {
                    Text(notice)
                        .font(.footnote)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .background(.yellow.opacity(0.2))
                }
                stepContent
                    .frame(maxHeight: .infinity)
                bottomBar
            }
            .navigationTitle(model.step.title)
            .toolbar {
                if mode == .edit {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Abbrechen") { dismiss() }
                    }
                }
            }
            .alert("Speichern fehlgeschlagen", isPresented: $model.isShowingSaveError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.saveErrorMessage)
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch model.step {
        case .leagues:
            LeagueSelectionStep(model: model)
        case .clubs:
            ClubSelectionStep(model: model)
        case .location:
            LocationStep()
        }
    }

    private var bottomBar: some View {
        HStack {
            if !model.isFirstStep {
                Button("Zurück") { model.back() }
            }
            Spacer()
            Text("Schritt \(model.stepNumber) von \(model.steps.count)")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
            if model.isLastStep {
                Button(mode == .firstRun ? "Los geht's" : "Speichern") { finish() }
                    .buttonStyle(.borderedProminent)
            } else {
                Button("Weiter") { model.next() }
                    .buttonStyle(.borderedProminent)
                    .disabled(!model.canGoForward)
            }
        }
        .padding()
        .background(.bar)
    }

    private func finish() {
        guard model.save(in: modelContext) else { return }
        if mode == .edit {
            dismiss()
        }
        // In first-run mode RootView switches to the tabs as soon as the record is saved.
    }
}

#Preview("Erster Start") {
    OnboardingView(staticData: PreviewData.staticData, preferences: UserPreferences(), mode: .firstRun)
        .modelContainer(for: StoredPreferences.self, inMemory: true)
}

#Preview("Bearbeiten") {
    OnboardingView(staticData: PreviewData.staticData, preferences: PreviewData.preferences, mode: .edit)
        .modelContainer(for: StoredPreferences.self, inMemory: true)
}
