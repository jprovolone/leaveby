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
    /// Where the sheet rests. Starts small so the map shows, or medium when launched with -expanded (UI tests).
    @State private var detent: PresentationDetent = MainView.startingDetent
    /// The size of the map, so the camera knows how much of it the sheet covers.
    @State private var mapSize: CGSize = .zero

    /// Height of the sheet at its smallest rest. Includes the room under the grabber.
    static let collapsedHeight: CGFloat = 213

    private static var startingDetent: PresentationDetent {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-large") { return .large }
        if arguments.contains("-expanded") { return .medium }
        return .height(MainView.collapsedHeight)
    }

    var body: some View {
        Map(position: $camera) {
            // Routes you did not pick, thin and grey, under the chosen ones.
            ForEach(model.plan?.legs ?? []) { leg in
                alternateLines(for: leg)
            }

            ForEach(model.plan?.legs ?? []) { leg in
                if !leg.path.isEmpty {
                    routeLine(leg.path.map { $0.clCoordinate }, color: Brand.mapColor(for: leg.trafficLevel))
                }
            }

            // How much time traffic adds to each drive, at the middle of the drive.
            ForEach(model.plan?.legs ?? []) { leg in
                if let middle = leg.midpoint, leg.trafficDelay >= 60 {
                    Annotation("", coordinate: middle.clCoordinate, anchor: .center) {
                        Text("+\(TripFormat.minutes(leg.trafficDelay)) min")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Brand.mapColor(for: leg.trafficLevel)))
                            .overlay(Capsule().stroke(Color.white, lineWidth: 2))
                    }
                }
            }

            if let start = model.start {
                Marker("Start", systemImage: "location.circle.fill", coordinate: start.coordinate)
                    .tint(Brand.blue)
            }

            ForEach(model.stops) { stop in
                Marker(
                    "Stop \(model.number(of: stop))",
                    systemImage: "\(model.number(of: stop)).circle.fill",
                    coordinate: stop.place.coordinate
                )
                .tint(Brand.sunrise)
            }

            if let destination = model.destination {
                Marker("Destination", systemImage: "flag.checkered", coordinate: destination.coordinate)
                    .tint(Brand.red)
            }
        }
        .mapStyle(.standard(elevation: .flat, showsTraffic: true))
        .tint(Brand.blue)
        .ignoresSafeArea()
        .overlay(alignment: .topLeading) {
            // The red and orange roads are traffic right now. The leave time uses traffic at the time you drive.
            Label("Live traffic", systemImage: "dot.radiowaves.left.and.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color(.systemBackground)))
                .padding(.leading, 16)
                .padding(.top, 62)
                .allowsHitTesting(false)
                .accessibilityIdentifier("liveTrafficLabel")
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { mapSize = $0 }
        .onChange(of: mapSize) { _, _ in
            frameRoute()
        }
        .onChange(of: detent) { _, _ in
            frameRoute()
        }
        .task {
            // Demo mode brings its own sample trip.
            guard !LeaveByApp.isDemoMode else { return }
            await model.defaultStartToCurrentLocation(using: location)
        }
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
                .presentationDetents([.height(MainView.collapsedHeight), .medium, .large], selection: $detent)
                .presentationBackground(Color(.systemGroupedBackground))
                .presentationBackgroundInteraction(.enabled)
                .presentationDragIndicator(.visible)
                .interactiveDismissDisabled()
        }
    }

    // MARK: Route lines

    /// One leg of the route: a slim line with a thin white casing. It is narrow on purpose, so the
    /// map's own live traffic (red and orange roads) shows on either side of it. The colour is this
    /// drive's predicted traffic at the time you would be on it: blue when clear, orange or red when it slows you.
    @MapContentBuilder
    private func routeLine(_ coordinates: [CLLocationCoordinate2D], color: Color) -> some MapContent {
        MapPolyline(coordinates: coordinates)
            .stroke(Color.white, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))

        MapPolyline(coordinates: coordinates)
            .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
    }

    /// The other routes offered for a drive, in grey.
    @MapContentBuilder
    private func alternateLines(for leg: Leg) -> some MapContent {
        ForEach(leg.options.indices, id: \.self) { index in
            if index != leg.choice, !leg.options[index].path.isEmpty {
                MapPolyline(coordinates: leg.options[index].path.map { $0.clCoordinate })
                    .stroke(Color(white: 0.62), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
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

    /// How much of the map the sheet covers at its current detent. The tallest detent is framed
    /// like the middle one, because the map is barely visible there anyway.
    private var sheetCover: CGFloat {
        if detent == .height(MainView.collapsedHeight) { return MainView.collapsedHeight }
        return mapSize.height * 0.5
    }

    /// The rect to frame, or nil when there is nothing to show or the map has no size yet.
    ///
    /// The route is centred in the part of the map the sheet leaves free, below the status bar and
    /// the "Live traffic" tag and above the sheet. The rect has the same shape as the map, so
    /// MapKit shows it exactly as computed instead of stretching it to fit.
    private var routeFrameRect: MKMapRect? {
        let points = framePoints
        guard let first = points.first, mapSize.width > 0, mapSize.height > 0 else { return nil }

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
        let routeWidth = max(maxX - minX, minimumSide)
        let routeHeight = max(maxY - minY, minimumSide)
        let centerX = (minX + maxX) / 2
        let centerY = (minY + maxY) / 2

        let screenWidth = Double(mapSize.width)
        let screenHeight = Double(mapSize.height)
        let topInset = 110.0
        let freeHeight = max(screenHeight - topInset - Double(sheetCover), 120)
        let margin = 1.3

        // Map points shown by the whole screen height, large enough that the route fits the free band and the width.
        var rectHeight = routeHeight * margin * screenHeight / freeHeight
        rectHeight = max(rectHeight, routeWidth * margin * screenHeight / screenWidth)
        let rectWidth = rectHeight * screenWidth / screenHeight

        // Put the route in the middle of the free band: that point sits (topInset + freeHeight / 2) from the top.
        let routeScreenY = topInset + freeHeight / 2
        let rect = MKMapRect(
            x: centerX - rectWidth / 2,
            y: centerY - rectHeight * routeScreenY / screenHeight,
            width: rectWidth,
            height: rectHeight
        )

        guard !rect.isNull, !rect.isEmpty else { return nil }
        return rect
    }
}
