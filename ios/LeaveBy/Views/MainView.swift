import SwiftUI
import MapKit

/// The whole app: a full screen map with the trip sheet over it.
///
/// The sheet is always presented, so the leave time stays in view while the map
/// behind it keeps its gestures. Recalculating is driven by `.task(id:)`, which
/// runs again every time the trip inputs change. The camera is reframed whenever
/// the plan or the places change, so the whole route stays above the sheet.
struct MainView: View {

    @StateObject private var model = LeaveByApp.makeViewModel()
    @StateObject private var search = PlaceSearch()
    @StateObject private var location = LocationService()

    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        Map(position: $camera) {
            ForEach(model.plan?.legs ?? []) { leg in
                if !leg.path.isEmpty {
                    routeLine(leg.path.map { $0.clCoordinate })
                }
            }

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
        .mapStyle(.standard(elevation: .flat, showsTraffic: true))
        .ignoresSafeArea()
        .task(id: model.trip) {
            await model.calculate()
        }
        .onChange(of: model.plan, initial: true) { _, _ in
            frameRoute()
        }
        .onChange(of: tripPlaces, initial: true) { _, _ in
            frameRoute()
        }
        .sheet(isPresented: .constant(true)) {
            TripSheet(model: model, search: search, location: location)
                .presentationDetents([.height(150), .medium, .large])
                .presentationBackgroundInteraction(.enabled)
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled()
        }
    }

    // MARK: Route lines

    /// One leg of the route, drawn the way Apple Maps does it: a light casing
    /// underneath and a narrower blue line on top.
    @MapContentBuilder
    private func routeLine(_ coordinates: [CLLocationCoordinate2D]) -> some MapContent {
        MapPolyline(coordinates: coordinates)
            .stroke(Color.white, style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))

        MapPolyline(coordinates: coordinates)
            .stroke(Color.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
    }

    // MARK: Camera

    /// Frames the whole route, or just the markers when the plan has no paths yet.
    private func frameRoute() {
        guard let rect = routeFrameRect else { return }
        withAnimation(.easeInOut(duration: 0.6)) {
            camera = .rect(rect)
        }
    }

    /// The places in the trip, in order. Watching this reframes the camera when a marker moves.
    private var tripPlaces: [Place] {
        var places: [Place] = []
        if let start = model.start {
            places.append(start)
        }
        places.append(contentsOf: model.stops.map { $0.place })
        if let destination = model.destination {
            places.append(destination)
        }
        return places
    }

    /// Every point the camera should show: the plan's paths, or the trip's places when there are none.
    private var framePoints: [CLLocationCoordinate2D] {
        let pathPoints = (model.plan?.legs ?? []).flatMap { $0.path }.map { $0.clCoordinate }
        if !pathPoints.isEmpty {
            return pathPoints
        }
        return tripPlaces.map { $0.coordinate }
    }

    /// The rect to frame: the points above plus padding, or nil when there is nothing to show.
    private var routeFrameRect: MKMapRect? {
        let points = framePoints
        guard let first = points.first else { return nil }

        let firstPoint = MKMapPoint(first)
        var minX = firstPoint.x
        var maxX = firstPoint.x
        var minY = firstPoint.y
        var maxY = firstPoint.y

        for coordinate in points.dropFirst() {
            let point = MKMapPoint(coordinate)
            minX = min(minX, point.x)
            maxX = max(maxX, point.x)
            minY = min(minY, point.y)
            maxY = max(maxY, point.y)
        }

        // A single point, or a dead straight route, has no area. Give it one so the camera has a size.
        let minimumSide: Double = 2_000
        let width = max(maxX - minX, minimumSide)
        let height = max(maxY - minY, minimumSide)
        let centerX = (minX + maxX) / 2
        let centerY = (minY + maxY) / 2

        // Generous padding, most of it at the bottom, so the route sits above the sheet.
        let sidePadding = width * 0.15
        let topPadding = height * 0.25
        let bottomPadding = height * 0.35

        let rect = MKMapRect(
            x: centerX - width / 2 - sidePadding,
            y: centerY - height / 2 - topPadding,
            width: width + sidePadding * 2,
            height: height + topPadding + bottomPadding
        )

        guard !rect.isNull, !rect.isEmpty else { return nil }
        return rect
    }
}
