import CoreLocation
import EventKit
import Foundation

/// One calendar event that could become a trip. Plain data, so the choosing rules can be tested.
struct CalendarCandidate: Identifiable, Hashable, Sendable {
    /// Unique per occurrence, so a repeating event does not collide with itself.
    var id: String
    var title: String
    var start: Date
    var end: Date
    var isAllDay: Bool = false
    /// The event's location text, which is often a name on one line and an address on the next.
    var location: String
    /// Set when Calendar already knows the exact spot.
    var latitude: Double? = nil
    var longitude: Double? = nil

    /// The first line of the location, for showing and for naming the destination.
    var placeName: String {
        let first = location.split(whereSeparator: \.isNewline).first.map(String.init) ?? location
        return first.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The whole location as one line, for a map search.
    var searchText: String {
        location
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
    }

    /// True when the location is somewhere you can drive to, not a video call link.
    var hasPhysicalLocation: Bool {
        let text = searchText.lowercased()
        guard !text.isEmpty else { return false }
        let online = ["://", "zoom.us", "teams.microsoft", "meet.google", "webex", "microsoft teams", "video call", "online", "virtual"]
        return !online.contains { text.contains($0) }
    }
}

/// The rules for which events are worth offering.
enum CalendarPicker {

    /// Events you could still drive to: timed, with a real place, not yet started, soonest first.
    static func upcoming(_ events: [CalendarCandidate], now: Date = Date()) -> [CalendarCandidate] {
        events
            .filter { !$0.isAllDay && $0.hasPhysicalLocation && $0.start > now }
            .sorted { $0.start < $1.start }
    }

    /// The soonest of those, or nil when there is none.
    static func next(_ events: [CalendarCandidate], now: Date = Date()) -> CalendarCandidate? {
        upcoming(events, now: now).first
    }
}

/// Reads the user's calendar and turns an event into a `Place`.
enum CalendarSource {

    enum Failure: LocalizedError {
        case denied

        var errorDescription: String? {
            "LeaveBy needs access to your calendar. You can turn it on in Settings."
        }
    }

    /// Events starting in the next `days` days, as candidates. Asks for permission the first time.
    /// Events you declined are left out.
    static func upcomingEvents(days: Int = 7, now: Date = Date()) async throws -> [CalendarCandidate] {
        let store = EKEventStore()
        guard try await store.requestFullAccessToEvents() else { throw Failure.denied }

        let end = Calendar.current.date(byAdding: .day, value: days, to: now) ?? now.addingTimeInterval(TimeInterval(days) * 86_400)
        let predicate = store.predicateForEvents(withStart: now, end: end, calendars: nil)

        let candidates: [CalendarCandidate] = store.events(matching: predicate).compactMap { event in
            let declined = event.attendees?.contains { $0.isCurrentUser && $0.participantStatus == .declined } ?? false
            guard !declined else { return nil }

            let structured = event.structuredLocation
            let structuredTitle = structured?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let text = structuredTitle.isEmpty ? (event.location ?? "") : structuredTitle
            let coordinate = structured?.geoLocation?.coordinate
            let key = (event.eventIdentifier ?? event.calendarItemIdentifier) + "@" + String(Int(event.startDate.timeIntervalSince1970))

            return CalendarCandidate(
                id: key,
                title: (event.title ?? "").isEmpty ? "Event" : (event.title ?? "Event"),
                start: event.startDate,
                end: event.endDate,
                isAllDay: event.isAllDay,
                location: text,
                latitude: coordinate?.latitude,
                longitude: coordinate?.longitude
            )
        }
        return CalendarPicker.upcoming(candidates, now: now)
    }

    /// The destination for an event: Calendar's own coordinates when it has them, else a map search near `center`.
    static func place(for event: CalendarCandidate, near center: CLLocationCoordinate2D?) async throws -> Place {
        if let latitude = event.latitude, let longitude = event.longitude {
            return Place(name: event.placeName, address: event.searchText, latitude: latitude, longitude: longitude)
        }
        var place = try await SpokenPlaceResolver.resolve(event.searchText, near: center)
        if place.name.isEmpty { place.name = event.placeName }
        return place
    }
}
