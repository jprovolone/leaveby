import Foundation
import CoreLocation

/// A deterministic stand in for MapKit, used by the -demo launch argument and by tests.
/// It touches no network, so the leave time is the same on every run.
///
/// Drive time is 12 minutes plus 1.6 minutes per kilometre, which is about a
/// 35 km/h average for in town driving.
struct DemoTravelTimeProvider: TravelTimeProvider {

    func travelTime(from: Place, to: Place, arriveBy: Date) async throws -> TimeInterval {
        let start = CLLocation(latitude: from.latitude, longitude: from.longitude)
        let end = CLLocation(latitude: to.latitude, longitude: to.longitude)
        let kilometres = start.distance(from: end) / 1_000
        return (12 + kilometres * 1.6) * 60
    }

    /// A short Nashville area trip: Spring Hill to the south, one stop in Franklin,
    /// then Kraft Drive in Nashville.
    static func demoTrip() -> Trip {
        let stop = Stop(
            place: Place(
                name: "Kroger",
                address: "1103 Murfreesboro Rd, Franklin, TN 37064",
                latitude: 35.9205,
                longitude: -86.8689
            ),
            minutes: 15
        )

        return Trip(
            start: Place(
                name: "Home",
                address: "4020 Chartwell Ct, Spring Hill, TN 37174",
                latitude: 35.7408,
                longitude: -86.9256
            ),
            stops: [stop],
            destination: Place(
                name: "Office",
                address: "2950 Kraft Dr, Nashville, TN 37204",
                latitude: 36.1188,
                longitude: -86.7712
            ),
            arriveBy: demoArriveBy()
        )
    }

    /// Tomorrow at 9:00 am, local time.
    static func demoArriveBy(now: Date = Date(), calendar: Calendar = .current) -> Date {
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86_400)
        var components = calendar.dateComponents([.year, .month, .day], from: tomorrow)
        components.hour = 9
        components.minute = 0
        components.second = 0
        return calendar.date(from: components) ?? tomorrow
    }
}
