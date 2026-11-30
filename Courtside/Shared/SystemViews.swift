import SwiftUI
import SafariServices
import EventKit
import EventKitUI
import CourtsideCore

/// Opens tickets and articles in `SFSafariViewController`.
struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}

/// Pre-filled calendar entry. The system editor needs no calendar permission; the user
/// confirms with "Hinzufügen".
struct CalendarEventEditor: UIViewControllerRepresentable {
    let draft: CalendarEventDraft
    let onDone: @MainActor () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onDone: onDone)
    }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = draft.title
        event.location = draft.location
        event.startDate = draft.start
        event.endDate = draft.end
        event.timeZone = BerlinTime.timeZone
        event.url = draft.url
        event.addAlarm(EKAlarm(relativeOffset: draft.alarmOffset))

        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    /// EventKitUI calls the delegate on the main thread; `@preconcurrency` lets the main-actor
    /// method satisfy the (not annotated) protocol requirement with a runtime check.
    @MainActor
    final class Coordinator: NSObject, @preconcurrency EKEventEditViewDelegate {
        let onDone: @MainActor () -> Void

        init(onDone: @escaping @MainActor () -> Void) {
            self.onDone = onDone
        }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            onDone()
        }
    }
}

/// Identifiable wrapper for `.sheet(item:)`.
struct CalendarDraftItem: Identifiable {
    let id = UUID()
    let draft: CalendarEventDraft
}
