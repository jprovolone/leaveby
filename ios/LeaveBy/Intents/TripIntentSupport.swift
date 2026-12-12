import Foundation
import MapKit

/// The parts of the Siri intent that do not touch the system, so unit tests can reach them.
enum TripIntentSupport {

    /// The next time the clock reads like `requested`. Siri hands over "9 AM" as today at 9, so when
    /// that has already passed the person means tomorrow.
    static func arrivalDate(_ requested: Date, now: Date = Date(), calendar: Calendar = .current) -> Date {
        var date = requested
        var days = 0
        while date <= now, days < 2 {
            guard let next = calendar.date(byAdding: .day, value: 1, to: date) else { break }
            date = next
            days += 1
        }
        return date
    }

    /// One short paragraph that Siri can speak and show.
    static func answer(trip: Trip, plan: Plan, now: Date = Date(), calendar: Calendar = .current) -> String {
        let leave = clock(plan.leaveAt, now: now, calendar: calendar)
        let arrive = clock(plan.arriveBy, now: now, calendar: calendar)
        let destination = trip.destination.name

        var sentence: String
        if plan.isLate(now: now) {
            sentence = "To reach \(destination) by \(arrive) you needed to leave at \(leave), and that has passed."
        } else {
            sentence = "Leave at \(leave) to reach \(destination) by \(arrive)."
        }

        switch trip.stops.count {
        case 0: break
        case 1: sentence += " That includes a stop at \(trip.stops[0].place.name)."
        default:
            let names = trip.stops.map { $0.place.name }
            let list = names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
            sentence += " That includes stops at \(list)."
        }

        sentence += " Driving is about \(TripFormat.minutes(plan.totalTravelTime)) minutes."
        let delay = TripFormat.minutes(plan.totalTrafficDelay)
        if delay >= 5 {
            sentence += " Traffic adds about \(delay) of that."
        }
        return sentence
    }

    /// "7:42 AM", with "tomorrow" or the weekday in front when it is not today.
    private static func clock(_ date: Date, now: Date, calendar: Calendar) -> String {
        let time = TripFormat.clockTime(date)
        if calendar.isDate(date, inSameDayAs: now) { return time }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return "tomorrow at \(time)"
        }
        let weekday = date.formatted(.dateTime.weekday(.wide))
        return "\(weekday) at \(time)"
    }
}

/// Why a spoken trip could not be planned. The text is what Siri says.
enum TripIntentError: Error, CustomLocalizedStringResourceConvertible {
    case placeNotFound(String)
    case noStart
    case noRoute
    case noEvent
    case calendarDenied

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .placeNotFound(let name):
            return "I couldn't find \(name). Try the street address or a more exact name."
        case .noStart:
            return "I don't know where you're starting from. Open LeaveBy once to allow location, or name a starting place."
        case .noRoute:
            return "I couldn't work out a drive for that trip."
        case .noEvent:
            return "I don't see an upcoming event with a place in the next 7 days."
        case .calendarDenied:
            return "LeaveBy can't read your calendar yet. Open LeaveBy, tap Plan from a calendar event, and allow access."
        }
    }
}

/// Turns a spoken name into a `Place` with a map search near where the person is.
enum SpokenPlaceResolver {

    static func resolve(_ text: String, near center: CLLocationCoordinate2D?) async throws -> Place {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw TripIntentError.placeNotFound(text) }

        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let center {
            request.region = MKCoordinateRegion(
                center: center,
                latitudinalMeters: 80_000,
                longitudinalMeters: 80_000
            )
        }

        let response: MKLocalSearch.Response
        do {
            response = try await MKLocalSearch(request: request).start()
        } catch {
            throw TripIntentError.placeNotFound(query)
        }
        guard let item = response.mapItems.first else { throw TripIntentError.placeNotFound(query) }

        let coordinate = item.placemark.coordinate
        return Place(
            name: item.name ?? query,
            address: item.placemark.title ?? "",
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
    }
}
