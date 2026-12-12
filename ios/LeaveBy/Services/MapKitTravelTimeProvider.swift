import Foundation
import MapKit

/// Real drive times, asked of Apple Maps.
///
/// The only `TravelTimeProvider` the shipping app uses. It is stateless: build a request,
/// ask for an ETA, and translate MapKit's errors into `RouteError`.
struct MapKitTravelTimeProvider: TravelTimeProvider {

    /// MapKit throttles bursts of requests, so wait this long and then try once more.
    private static let retryDelay: Duration = .seconds(2)

    func travelTime(from: Place, to: Place, arriveBy: Date) async throws -> TimeInterval {
        do {
            return try await expectedTravelTime(from: from, to: to, arriveBy: arriveBy)
        } catch let error as RouteError where error == .throttled {
            _ = try? await Task.sleep(for: Self.retryDelay)
            return try await expectedTravelTime(from: from, to: to, arriveBy: arriveBy)
        }
    }

    /// A single ETA request. Throws `RouteError`, never a raw MapKit error.
    @MainActor
    private func expectedTravelTime(from: Place, to: Place, arriveBy: Date) async throws -> TimeInterval {
        let request = Self.makeRequest(from: from, to: to, arriveBy: arriveBy)
        do {
            let response = try await MKDirections(request: request).calculateETA()
            return response.expectedTravelTime
        } catch {
            throw Self.routeError(error, from: from, to: to)
        }
    }

    private static func makeRequest(from: Place, to: Place, arriveBy: Date) -> MKDirections.Request {
        let request = MKDirections.Request()
        request.source = from.mapItem
        request.destination = to.mapItem
        request.transportType = .automobile
        if arriveBy > Date() {
            request.arrivalDate = arriveBy
        } else {
            // MapKit rejects dates in the past, so fall back to "leave now".
            request.departureDate = Date()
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
