import Foundation
import MapKit

/// Real drive times, asked of Apple Maps.
///
/// The only `TravelTimeProvider` the shipping app uses. It is stateless: build a request,
/// ask for a route, and translate MapKit's errors into `RouteError`.
struct MapKitTravelTimeProvider: TravelTimeProvider {

    /// MapKit throttles bursts of requests, so wait this long and then try once more.
    private static let retryDelay: Duration = .seconds(2)

    func travelTime(from: Place, to: Place, timing: Timing) async throws -> TimeInterval {
        try await route(from: from, to: to, timing: timing).travelTime
    }

    func route(from: Place, to: Place, timing: Timing) async throws -> RouteInfo {
        guard let first = try await routes(from: from, to: to, timing: timing).first else {
            throw RouteError.noRoute(from: from.name, to: to.name)
        }
        return first
    }

    func routes(from: Place, to: Place, timing: Timing) async throws -> [RouteInfo] {
        do {
            return try await routeList(from: from, to: to, timing: timing)
        } catch let error as RouteError where error == .throttled {
            _ = try? await Task.sleep(for: Self.retryDelay)
            return try await routeList(from: from, to: to, timing: timing)
        }
    }

    /// A single directions request that asks for alternate routes too, fastest first.
    /// We keep the whole route, not just the ETA, so we get the drawn line, the road name and the length.
    /// Throws `RouteError`, never a raw MapKit error.
    @MainActor
    private func routeList(from: Place, to: Place, timing: Timing) async throws -> [RouteInfo] {
        let request = Self.makeRequest(from: from, to: to, timing: timing)
        request.requestsAlternateRoutes = true
        do {
            let response = try await MKDirections(request: request).calculate()
            let found = response.routes.sorted { $0.expectedTravelTime < $1.expectedTravelTime }
            guard !found.isEmpty else {
                throw RouteError.noRoute(from: from.name, to: to.name)
            }
            // The baseline is a bonus. If it fails the routes are still good, just without a traffic delay.
            let freeFlow = await freeFlowTime(from: from, to: to)
            return found.map { route in
                RouteInfo(
                    travelTime: route.expectedTravelTime,
                    path: Self.coordinates(of: route.polyline),
                    freeFlowTime: freeFlow,
                    name: route.name,
                    distance: route.distance
                )
            }
        } catch {
            throw Self.routeError(error, from: from, to: to)
        }
    }

    /// How long the drive takes at 3 am, when the road is empty. The difference from the
    /// traffic aware time is what traffic adds. Cached per pair of places, because the
    /// empty road time does not change when the user moves the clock around.
    /// Returns nil when MapKit cannot say, and never throws.
    @MainActor
    private func freeFlowTime(from: Place, to: Place) async -> TimeInterval? {
        let key = FreeFlowCache.key(from: from, to: to)
        if let cached = await FreeFlowCache.shared.value(for: key) {
            return cached
        }

        let request = MKDirections.Request()
        request.source = from.mapItem
        request.destination = to.mapItem
        request.transportType = .automobile
        request.requestsAlternateRoutes = false
        request.departureDate = Self.nextOffPeak()

        guard let response = try? await MKDirections(request: request).calculate(),
              let best = response.routes.first else {
            return nil
        }
        await FreeFlowCache.shared.store(best.expectedTravelTime, for: key)
        return best.expectedTravelTime
    }

    /// The next 3 am, at least ten minutes from now.
    private static func nextOffPeak(now: Date = Date(), calendar: Calendar = .current) -> Date {
        let earliest = now.addingTimeInterval(600)
        let next = calendar.nextDate(
            after: earliest,
            matching: DateComponents(hour: 3, minute: 0),
            matchingPolicy: .nextTime
        )
        return next ?? earliest.addingTimeInterval(86_400)
    }

    /// The polyline as our own coordinate type.
    private static func coordinates(of polyline: MKPolyline) -> [Coordinate] {
        let count = polyline.pointCount
        var coordinates = [CLLocationCoordinate2D](
            repeating: CLLocationCoordinate2D(latitude: 0, longitude: 0),
            count: count
        )
        polyline.getCoordinates(&coordinates, range: NSRange(location: 0, length: count))
        return coordinates.map { Coordinate($0) }
    }

    private static func makeRequest(from: Place, to: Place, timing: Timing) -> MKDirections.Request {
        let request = MKDirections.Request()
        request.source = from.mapItem
        request.destination = to.mapItem
        request.transportType = .automobile
        switch timing {
        case .arriveBy(let date):
            if date > Date() {
                request.arrivalDate = date
            } else {
                // MapKit rejects dates in the past, so fall back to "leave now".
                request.departureDate = Date()
            }
        case .departAt(let date):
            request.departureDate = max(date, Date())
        }
        return request
    }

    private static func routeError(_ error: Error, from origin: Place, to destination: Place) -> RouteError {
        if let routeError = error as? RouteError {
            return routeError
        }
        guard let mapKitError = error as? MKError else {
            return .underlying(error.localizedDescription)
        }
        switch mapKitError.code {
        case .directionsNotFound:
            return .noRoute(from: origin.name, to: destination.name)
        case .loadingThrottled:
            return .throttled
        default:
            return .underlying(error.localizedDescription)
        }
    }
}

extension Place {
    /// The place as a MapKit item, for routing and search requests.
    var mapItem: MKMapItem {
        let placemark = MKPlacemark(coordinate: coordinate)
        let item = MKMapItem(placemark: placemark)
        item.name = name
        return item
    }
}

/// Remembers empty road drive times so moving the clock does not ask MapKit again.
actor FreeFlowCache {
    static let shared = FreeFlowCache()

    private var storage: [String: TimeInterval] = [:]

    static func key(from: Place, to: Place) -> String {
        func part(_ place: Place) -> String {
            String(format: "%.4f,%.4f", place.latitude, place.longitude)
        }
        return part(from) + ">" + part(to)
    }

    func value(for key: String) -> TimeInterval? {
        storage[key]
    }

    func store(_ value: TimeInterval, for key: String) {
        storage[key] = value
    }
}
