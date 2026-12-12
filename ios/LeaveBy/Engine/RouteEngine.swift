import Foundation

/// Works backwards from the arrival deadline to work out when you have to leave.
///
/// Ported from the old Python `calculate_route`, minus its bug where the reported
/// arrival time was really the departure from the stop. Here every leg reports the
/// true times at both ends of the drive.
enum RouteEngine {
    static func plan(for trip: Trip, provider: TravelTimeProvider) async throws -> Plan {
        // Start, then each stop, then the destination.
        var points: [Place] = [trip.start]
        points.append(contentsOf: trip.stops.map { $0.place })
        points.append(trip.destination)

        let lastIndex = points.count - 1
        var legsBackwards: [Leg] = []

        // The time we must be at `points[i]`. For the destination that is `arriveBy`.
        var targetArrival = trip.arriveBy

        for i in stride(from: lastIndex, through: 1, by: -1) {
            let from = points[i - 1]
            let to = points[i]

            // The legs are queried one at a time: each answer feeds the next query.
            let route = try await provider.route(from: from, to: to, arriveBy: targetArrival)
            let travel = route.travelTime

            let arrival = targetArrival
            let departure = arrival.addingTimeInterval(-travel)

            // The destination is not a stop, so nothing is spent there.
            let dwellAtDestination: TimeInterval
            if i == lastIndex {
                dwellAtDestination = 0
            } else {
                dwellAtDestination = TimeInterval(trip.stops[i - 1].minutes * 60)
            }

            legsBackwards.append(
                Leg(
                    from: from,
                    to: to,
                    travelTime: travel,
                    departure: departure,
                    arrival: arrival,
                    dwellAtDestination: dwellAtDestination,
                    path: route.path
                )
            )

            // We leave this point, then must still sit through the dwell at the point
            // we came from before that point's own leg begins. The start has no dwell.
            let dwellAtPrevious: TimeInterval
            if i - 1 >= 1 {
                dwellAtPrevious = TimeInterval(trip.stops[i - 2].minutes * 60)
            } else {
                dwellAtPrevious = 0
            }
            targetArrival = departure.addingTimeInterval(-dwellAtPrevious)
        }

        let legs = Array(legsBackwards.reversed())
        let leaveAt = legs.first?.departure ?? trip.arriveBy
        return Plan(leaveAt: leaveAt, arriveBy: trip.arriveBy, legs: legs)
    }
}
