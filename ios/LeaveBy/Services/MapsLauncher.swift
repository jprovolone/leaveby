import Foundation
import MapKit

/// Hands the whole trip to Apple Maps, so the same route can be followed there.
enum MapsLauncher {

    /// Opens Apple Maps with the trip as a driving route: start, stops in order, then destination.
    @MainActor
    static func open(_ trip: Trip) {
        var items = [trip.start.mapItem]
        items.append(contentsOf: trip.stops.map { $0.place.mapItem })
        items.append(trip.destination.mapItem)

        MKMapItem.openMaps(
            with: items,
            launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving]
        )
    }
}
