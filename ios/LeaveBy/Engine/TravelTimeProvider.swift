import Foundation

/// One drive's answer: how long it takes and the drawn route geometry.
struct RouteInfo: Sendable {
    var travelTime: TimeInterval
    var path: [Coordinate]
    /// The drive time with an empty road, when the provider can tell. Nil when unknown.
    var freeFlowTime: TimeInterval? = nil
}

/// Anything that can say how long a drive takes. The real one asks MapKit, tests use a fake.
protocol TravelTimeProvider: Sendable {
    /// Drive time in seconds from `from` to `to` for the given timing: arriving at, or departing at, a time.
    func travelTime(from: Place, to: Place, timing: Timing) async throws -> TimeInterval

    /// Drive time plus the drawn route between the two places.
    func route(from: Place, to: Place, timing: Timing) async throws -> RouteInfo
}

extension TravelTimeProvider {
    /// Default: ask for the drive time only and report no geometry, so a
    /// provider that only knows drive times still compiles.
    func route(from: Place, to: Place, timing: Timing) async throws -> RouteInfo {
        let seconds = try await travelTime(from: from, to: to, timing: timing)
        return RouteInfo(travelTime: seconds, path: [])
    }
}

enum RouteError: Error, LocalizedError, Equatable {
    case noRoute(from: String, to: String)
    case throttled
    case underlying(String)

    var errorDescription: String? {
        switch self {
        case .noRoute(let a, let b): return "No driving route from \(a) to \(b)."
        case .throttled: return "Apple Maps is busy. Try again in a minute."
        case .underlying(let m): return m
        }
    }
}
