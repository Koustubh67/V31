import SwiftUI
import EventKit
import EventKitUI

/// System "Add Event" editor, pre-filled with the appointment.
///
/// On iOS 17+ `EKEventEditViewController` runs out of process, so the app needs no
/// calendar permission and never reads the user's calendar.
struct CalendarEventSheet: UIViewControllerRepresentable {
    let booking: LocalBooking
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = "\(booking.serviceName) · \(booking.businessName)"
        event.startDate = booking.startDate
        event.endDate = booking.endDate
        event.location = booking.businessAddress
        event.notes = "LocalPulse booking reference #\(booking.reference)"
        event.addAlarm(EKAlarm(relativeOffset: -30 * 60))

        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let dismiss: DismissAction

        init(dismiss: DismissAction) {
            self.dismiss = dismiss
        }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            dismiss()
        }
    }
}
