import Foundation
import MapKit
import UIKit

/// The navigation apps a trip can be handed to.
enum MapsApp: String, CaseIterable, Identifiable {
    case apple
    case google

    var id: String { rawValue }

    var title: String {
        switch self {
        case .apple: return "Apple Maps"
        case .google: return "Google Maps"
        }
    }
}

/// Hands the whole trip to a maps app, so the same route can be followed there.
enum MapsLauncher {

    /// True when Google Maps is installed. Needs `comgooglemaps` in LSApplicationQueriesSchemes.
    @MainActor
    static var googleMapsInstalled: Bool {
        guard let url = URL(string: "comgooglemaps://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    @MainActor
    static func open(_ trip: Trip, in app: MapsApp) {
        switch app {
        case .apple: openApple(trip)
        case .google: openGoogle(trip)
        }
    }

    /// Opens Apple Maps with the trip as a driving route: start, stops in order, then destination.
    @MainActor
    private static func openApple(_ trip: Trip) {
        var items = [trip.start.mapItem]
        items.append(contentsOf: trip.stops.map { $0.place.mapItem })
        items.append(trip.destination.mapItem)

        MKMapItem.openMaps(
            with: items,
            launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving]
        )
    }

    /// Opens Google Maps with the same route. The link opens the Google Maps app when it is
    /// installed and falls back to the web page when it is not.
    @MainActor
    private static func openGoogle(_ trip: Trip) {
        guard let url = googleURL(for: trip) else { return }
        UIApplication.shared.open(url, options: [.universalLinksOnly: true]) { opened in
            if !opened {
                UIApplication.shared.open(url)
            }
        }
    }

    /// The Google Maps directions link for a trip, using coordinates so every place resolves exactly.
    static func googleURL(for trip: Trip) -> URL? {
        var components = URLComponents(string: "https://www.google.com/maps/dir/")
        var items = [
            URLQueryItem(name: "api", value: "1"),
            URLQueryItem(name: "origin", value: coordinateText(trip.start)),
            URLQueryItem(name: "destination", value: coordinateText(trip.destination)),
            URLQueryItem(name: "travelmode", value: "driving")
        ]
        if !trip.stops.isEmpty {
            let waypoints = trip.stops.map { coordinateText($0.place) }.joined(separator: "|")
            items.append(URLQueryItem(name: "waypoints", value: waypoints))
        }
        components?.queryItems = items
        return components?.url
    }

    private static func coordinateText(_ place: Place) -> String {
        "\(place.latitude),\(place.longitude)"
    }
}
