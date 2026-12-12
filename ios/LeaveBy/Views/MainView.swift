import SwiftUI
import MapKit

/// The whole app: a full screen map with the trip sheet over it.
///
/// The sheet is always presented, so the leave time stays in view while the map
/// behind it keeps its gestures. Recalculating is driven by `.task(id:)`, which
/// runs again every time the trip inputs change.
struct MainView: View {

    @StateObject private var model = LeaveByApp.makeViewModel()
    @StateObject private var search = PlaceSearch()
    @StateObject private var location = LocationService()

    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $camera) {
            if let start = model.start {
                Marker("Start", systemImage: "location.circle.fill", coordinate: start.coordinate)
                    .tint(.blue)
            }

            ForEach(model.stops) { stop in
                Marker(
                    "Stop \(model.number(of: stop))",
                    systemImage: "\(model.number(of: stop)).circle.fill",
                    coordinate: stop.place.coordinate
                )
                .tint(.orange)
            }

            if let destination = model.destination {
                Marker("Destination", systemImage: "flag.checkered", coordinate: destination.coordinate)
                    .tint(.red)
            }
        }
        .ignoresSafeArea()
        .task(id: model.trip) {
            await model.calculate()
        }
        .sheet(isPresented: .constant(true)) {
            TripSheet(model: model, search: search, location: location)
                .presentationDetents([.height(120), .medium, .large])
                .presentationBackgroundInteraction(.enabled)
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled()
        }
    }
}
