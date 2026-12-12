import Foundation
import CoreLocation

/// A latitude and longitude pair. Plain data so it can be saved, compared and sent across actors.
struct Coordinate: Hashable, Codable, Sendable {
    var latitude: Double
    var longitude: Double

    init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    init(_ c: CLLocationCoordinate2D) {
        self.latitude = c.latitude
        self.longitude = c.longitude
    }

    var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// A named point on the map. Plain data so it can be saved, compared and faked in tests.
struct Place: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var name: String
    var address: String
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// A stop between the start and the destination, with how long you stay there.
struct Stop: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var place: Place
    var minutes: Int = 10
}

/// Which end of the trip the user's chosen time pins down.
enum TimeMode: String, Hashable, Codable, Sendable, CaseIterable {
    /// The chosen time is when you leave. LeaveBy works out when you arrive.
    case leaveAt
    /// The chosen time is when you must arrive. LeaveBy works out when to leave.
    case arriveBy

    var title: String {
        switch self {
        case .leaveAt: return "Leave at"
        case .arriveBy: return "Arrive by"
        }
    }
}

/// What a single drive is anchored to when asking for traffic: its start or its end.
enum Timing: Hashable, Sendable {
    case arriveBy(Date)
    case departAt(Date)

    var date: Date {
        switch self {
        case .arriveBy(let d), .departAt(let d): return d
        }
    }
}

/// What the user enters: where from, where to, in between, and the time that pins the trip down.
struct Trip: Hashable, Codable, Sendable {
    var start: Place
    var stops: [Stop] = []
    var destination: Place
    var mode: TimeMode = .arriveBy
    /// When you leave (`.leaveAt`) or when you must arrive (`.arriveBy`).
    var time: Date
}

/// One drive between two points. `departure` and `arrival` are the times at the two ends of the drive.
/// `dwellAtDestination` is how long you stay at `to` before the next leg starts (zero for the final destination).
struct Leg: Identifiable, Hashable, Sendable {
    var id = UUID()
    var from: Place
    var to: Place
    var travelTime: TimeInterval
    var departure: Date
    var arrival: Date
    var dwellAtDestination: TimeInterval
    /// The drawn route for this drive. Empty when the provider has no geometry.
    var path: [Coordinate] = []
}

/// The result: when to leave and the legs in chronological order.
struct Plan: Hashable, Sendable {
    var leaveAt: Date
    var arriveBy: Date
    var legs: [Leg]
    /// Which end the user pinned down. The other end is what the engine worked out.
    var mode: TimeMode = .arriveBy

    var totalTravelTime: TimeInterval { legs.reduce(0) { $0 + $1.travelTime } }
    var totalDwell: TimeInterval { legs.reduce(0) { $0 + $1.dwellAtDestination } }
    /// True when the leave time is already behind us, so the trip cannot be made on time.
    func isLate(now: Date = Date()) -> Bool { leaveAt < now }
}
