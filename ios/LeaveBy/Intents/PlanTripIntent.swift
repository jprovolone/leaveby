import AppIntents
import Foundation

/// "Hey Siri, when should I leave with LeaveBy?" Asks where and when, plans the drive
/// through any stops, says when to leave, and can set a reminder for it.
struct PlanTripIntent: AppIntent {

    static var title: LocalizedStringResource = "When Should I Leave"
    static var description = IntentDescription(
        "Works out when to leave to arrive on time, through any stops, and can set a reminder."
    )

    @Parameter(title: "Destination", requestValueDialog: "Where are you going?")
    var destination: String

    @Parameter(title: "Arrive by", requestValueDialog: "What time do you need to be there?")
    var arriveBy: Date

    @Parameter(title: "Stops")
    var stops: [String]?

    @Parameter(title: "Minutes at each stop", default: 10)
    var minutesAtStops: Int

    @Parameter(title: "Start from")
    var startPlace: String?

    @Parameter(title: "Remind me", default: false)
    var addReminder: Bool

    @Parameter(title: "Minutes early", default: 10)
    var reminderMinutesBefore: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Arrive at \(\.$destination) by \(\.$arriveBy)") {
            \.$stops
            \.$minutesAtStops
            \.$startPlace
            \.$addReminder
            \.$reminderMinutesBefore
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        // Where the drive starts: a named place, or wherever the phone is.
        let here = await LocationService().requestCurrentPlace()
        let start: Place
        if let name = startPlace, !name.trimmingCharacters(in: .whitespaces).isEmpty {
            start = try await SpokenPlaceResolver.resolve(name, near: here?.coordinate)
        } else if let here {
            start = here
        } else {
            throw TripIntentError.noStart
        }

        // Everything else is searched near the start, so "Kroger" means the close one.
        let end = try await SpokenPlaceResolver.resolve(destination, near: start.coordinate)
        var stopList: [Stop] = []
        for name in stops ?? [] {
            let place = try await SpokenPlaceResolver.resolve(name, near: start.coordinate)
            stopList.append(Stop(place: place, minutes: max(0, minutesAtStops)))
        }

        let trip = Trip(
            start: start,
            stops: stopList,
            destination: end,
            mode: .arriveBy,
            time: TripIntentSupport.arrivalDate(arriveBy)
        )

        let plan: Plan
        do {
            plan = try await RouteEngine.plan(for: trip, provider: MapKitTravelTimeProvider())
        } catch {
            throw TripIntentError.noRoute
        }

        var text = TripIntentSupport.answer(trip: trip, plan: plan)
        if addReminder {
            do {
                let due = try await ReminderMaker.create(trip: trip, plan: plan, minutesBefore: max(0, reminderMinutesBefore))
                text += " I set a reminder for \(TripFormat.clockTime(due))."
            } catch {
                text += " I couldn't set the reminder: \(error.localizedDescription)"
            }
        }
        return .result(value: text, dialog: IntentDialog(stringLiteral: text))
    }
}

/// The spoken phrases. Each one has to contain the app name, which is how Siri knows to come here.
struct LeaveByShortcuts: AppShortcutsProvider {

    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlanTripIntent(),
            phrases: [
                "When should I leave with \(.applicationName)",
                "Ask \(.applicationName) when to leave",
                "Plan a trip with \(.applicationName)",
                "\(.applicationName) leave time"
            ],
            shortTitle: "When to leave",
            systemImageName: "clock.arrow.circlepath"
        )
    }
}
