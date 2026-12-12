import EventKit
import Foundation

/// Creates a reminder in the Reminders app for when to leave.
enum ReminderMaker {

    enum Failure: LocalizedError {
        case denied
        case tooLate
        case noList

        var errorDescription: String? {
            switch self {
            case .denied: return "LeaveBy needs access to Reminders. You can turn it on in Settings."
            case .tooLate: return "That time has already passed."
            case .noList: return "There is no Reminders list to save to."
            }
        }
    }

    /// When the reminder should go off: the leave time, or some minutes before it.
    static func dueDate(leaveAt: Date, minutesBefore: Int) -> Date {
        leaveAt.addingTimeInterval(-TimeInterval(minutesBefore * 60))
    }

    /// The text under the reminder title: the arrival time and the stops.
    static func notes(trip: Trip, plan: Plan) -> String {
        var lines = ["Arrive at \(trip.destination.name) by \(TripFormat.clockTime(plan.arriveBy))."]
        if !trip.stops.isEmpty {
            let stops = trip.stops.map { "\($0.place.name) (\($0.minutes) min)" }.joined(separator: ", ")
            lines.append("Stops: \(stops).")
        }
        lines.append("Planned with LeaveBy.")
        return lines.joined(separator: "\n")
    }

    /// Saves the reminder and returns when it will go off.
    @discardableResult
    static func create(trip: Trip, plan: Plan, minutesBefore: Int) async throws -> Date {
        let due = dueDate(leaveAt: plan.leaveAt, minutesBefore: minutesBefore)
        guard due > Date() else { throw Failure.tooLate }

        let store = EKEventStore()
        guard try await store.requestFullAccessToReminders() else { throw Failure.denied }
        guard let list = store.defaultCalendarForNewReminders() else { throw Failure.noList }

        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = "Leave for \(trip.destination.name)"
        reminder.notes = notes(trip: trip, plan: plan)
        reminder.dueDateComponents = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: due
        )
        reminder.addAlarm(EKAlarm(absoluteDate: due))
        try store.save(reminder, commit: true)
        return due
    }
}
