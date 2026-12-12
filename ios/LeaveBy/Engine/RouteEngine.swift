import Foundation

/// Works out the whole trip from the one time the user pinned down.
///
/// Arrive by: start at the destination and walk backwards, so the answer is when to leave.
/// Leave at: start at the start and walk forwards, so the answer is when you arrive.
/// Either way every leg reports the true times at both ends of the drive, and each
/// answer from the provider feeds the next question.
enum RouteEngine {
    static func plan(for trip: Trip, provider: TravelTimeProvider) async throws -> Plan {
        // Start, then each stop, then the destination.
        var points: [Place] = [trip.start]
        points.append(contentsOf: trip.stops.map { $0.place })
        points.append(trip.destination)

        switch trip.mode {
        case .arriveBy:
            return try await planBackwards(trip: trip, points: points, provider: provider)
        case .leaveAt:
            return try await planForwards(trip: trip, points: points, provider: provider)
        }
    }

    private static func planBackwards(trip: Trip, points: [Place], provider: TravelTimeProvider) async throws -> Plan {
        let lastIndex = points.count - 1
        var legsBackwards: [Leg] = []

        // The time we must be at `points[i]`. For the destination that is the arrival time.
        var targetArrival = trip.time

        for i in stride(from: lastIndex, through: 1, by: -1) {
            let from = points[i - 1]
            let to = points[i]

            let (options, choice) = try await chooseRoute(trip: trip, from: from, to: to, timing: .arriveBy(targetArrival), provider: provider)
            let route = options[choice]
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
                    path: route.path,
                    freeFlowTime: route.freeFlowTime,
                    options: options,
                    choice: choice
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
        let leaveAt = legs.first?.departure ?? trip.time
        return Plan(leaveAt: leaveAt, arriveBy: trip.time, legs: legs, mode: .arriveBy)
    }

    private static func planForwards(trip: Trip, points: [Place], provider: TravelTimeProvider) async throws -> Plan {
        let lastIndex = points.count - 1
        var legs: [Leg] = []

        // The time we set off from `points[i - 1]`. For the start that is the chosen time.
        var departure = trip.time

        for i in 1...lastIndex {
            let from = points[i - 1]
            let to = points[i]

            let (options, choice) = try await chooseRoute(trip: trip, from: from, to: to, timing: .departAt(departure), provider: provider)
            let route = options[choice]
            let travel = route.travelTime
            let arrival = departure.addingTimeInterval(travel)

            let dwellAtDestination: TimeInterval
            if i == lastIndex {
                dwellAtDestination = 0
            } else {
                dwellAtDestination = TimeInterval(trip.stops[i - 1].minutes * 60)
            }

            legs.append(
                Leg(
                    from: from,
                    to: to,
                    travelTime: travel,
                    departure: departure,
                    arrival: arrival,
                    dwellAtDestination: dwellAtDestination,
                    path: route.path,
                    freeFlowTime: route.freeFlowTime,
                    options: options,
                    choice: choice
                )
            )

            departure = arrival.addingTimeInterval(dwellAtDestination)
        }

        let arriveAt = legs.last?.arrival ?? trip.time
        return Plan(leaveAt: trip.time, arriveBy: arriveAt, legs: legs, mode: .leaveAt)
    }

    /// Asks for the routes of one drive and picks the one the user chose, or the fastest.
    private static func chooseRoute(
        trip: Trip,
        from: Place,
        to: Place,
        timing: Timing,
        provider: TravelTimeProvider
    ) async throws -> ([RouteInfo], Int) {
        let options = try await provider.routes(from: from, to: to, timing: timing)
        guard !options.isEmpty else {
            throw RouteError.noRoute(from: from.name, to: to.name)
        }
        let wanted = trip.routeChoices[Trip.legKey(from: from, to: to)]
        let index = options.firstIndex { $0.name == wanted && !$0.name.isEmpty } ?? 0
        return (options, index)
    }
}
