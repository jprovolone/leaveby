import SwiftUI
import MapKit

/// Which place the search sheet is open for.
enum EditField: Identifiable, Hashable {
    case start
    case destination
    case newStop

    var id: String {
        switch self {
        case .start: return "start"
        case .destination: return "destination"
        case .newStop: return "newStop"
        }
    }
}

/// The always open bottom sheet: the headline leave time, then the editable trip.
///
/// The header sits outside the `List` on purpose. At the smallest detent only the
/// header shows, so the leave time is readable without opening the sheet.
struct TripSheet: View {

    @ObservedObject var model: TripViewModel
    @ObservedObject var search: PlaceSearch
    @ObservedObject var location: LocationService

    @State private var editing: EditField? = nil

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            tripList
        }
        .sheet(item: $editing) { field in
            PlaceSearchSheet(search: search, region: searchRegion) { place in
                apply(place, to: field)
                editing = nil
            }
        }
        .sensoryFeedback(.success, trigger: model.plan)
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                if let plan = model.plan {
                    Text("LeaveBy")
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Text("Leave at \(TripFormat.clockTime(plan.leaveAt))")
                        .font(.largeTitle.bold())
                        .monospacedDigit()
                        .accessibilityIdentifier("leaveAtLabel")

                    Text(TripFormat.summary(plan))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    if plan.isLate() {
                        Label("Leave time has passed, so this arrival is at risk.", systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.orange)
                    }
                } else {
                    Text("LeaveBy")
                        .font(.largeTitle.bold())

                    Text(statusLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            openInMapsButton
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    /// Hands the trip to Apple Maps. It sits in the header so it stays reachable at the smallest detent.
    private var openInMapsButton: some View {
        Button {
            if let trip = model.trip {
                MapsLauncher.open(trip)
            }
        } label: {
            Label("Maps", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.regular)
        .accessibilityLabel("Open route in Apple Maps")
        .disabled(model.trip == nil)
    }

    private var statusLine: String {
        if model.isCalculating {
            return "Working out your leave time."
        }
        if !model.isReady {
            return "Add a start and a destination to see your leave time."
        }
        return "No plan for this trip yet."
    }

    // MARK: List

    private var tripList: some View {
        List {
            Section("Start") {
                placeRow(
                    systemImage: "location.circle.fill",
                    tint: .blue,
                    place: model.start,
                    placeholder: "Choose a start"
                ) {
                    editing = .start
                }
                .accessibilityIdentifier("startRow")

                Button {
                    Task {
                        await model.useCurrentLocationAsStart(using: location)
                    }
                } label: {
                    Label("Use current location", systemImage: "location.fill")
                }
                .accessibilityIdentifier("useCurrentLocationButton")
            }

            Section {
                ForEach($model.stops) { $stop in
                    StopRow(number: model.number(of: stop), stop: $stop)
                }
                .onMove { source, destination in
                    model.moveStops(from: source, to: destination)
                }
                .onDelete { offsets in
                    model.removeStops(at: offsets)
                }

                Button {
                    editing = .newStop
                } label: {
                    Label("Add stop", systemImage: "plus.circle.fill")
                }
                .accessibilityIdentifier("addStopButton")
            } header: {
                HStack {
                    Text("Stops")
                    Spacer()
                    EditButton()
                }
            } footer: {
                Text("Drag a stop to reorder it, or swipe left to remove it.")
            }

            Section("Destination") {
                placeRow(
                    systemImage: "flag.checkered",
                    tint: .red,
                    place: model.destination,
                    placeholder: "Choose a destination"
                ) {
                    editing = .destination
                }
                .accessibilityIdentifier("destinationRow")
            }

            Section {
                DatePicker(
                    "Arrive by",
                    selection: $model.arriveBy,
                    displayedComponents: [.date, .hourAndMinute]
                )
                .accessibilityIdentifier("arriveByPicker")
            } footer: {
                Text("LeaveBy works back from this time to find when to leave.")
            }

            if let message = model.errorMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Button("Dismiss") {
                        model.clearError()
                    }
                }
            }

            if let plan = model.plan {
                Section("Timeline") {
                    ResultsView(plan: plan)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: Rows

    private func placeRow(
        systemImage: String,
        tint: Color,
        place: Place?,
        placeholder: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text(place?.name ?? placeholder)
                        .foregroundStyle(place == nil ? Color.secondary : Color.primary)

                    if let address = place?.address, !address.isEmpty {
                        Text(address)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Search

    private func apply(_ place: Place, to field: EditField) {
        switch field {
        case .start:
            model.start = place
        case .destination:
            model.destination = place
        case .newStop:
            model.addStop(place)
        }
    }

    /// The area the search sheet should favour: everything already in the trip, or
    /// Nashville when the trip is still empty.
    private var searchRegion: MKCoordinateRegion {
        var places: [Place] = []
        if let start = model.start {
            places.append(start)
        }
        places.append(contentsOf: model.stops.map { $0.place })
        if let destination = model.destination {
            places.append(destination)
        }

        guard let first = places.first else {
            return MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 36.1627, longitude: -86.7816),
                span: MKCoordinateSpan(latitudeDelta: 0.4, longitudeDelta: 0.4)
            )
        }

        var minLatitude = first.latitude
        var maxLatitude = first.latitude
        var minLongitude = first.longitude
        var maxLongitude = first.longitude

        for place in places {
            minLatitude = min(minLatitude, place.latitude)
            maxLatitude = max(maxLatitude, place.latitude)
            minLongitude = min(minLongitude, place.longitude)
            maxLongitude = max(maxLongitude, place.longitude)
        }

        let center = CLLocationCoordinate2D(
            latitude: (minLatitude + maxLatitude) / 2,
            longitude: (minLongitude + maxLongitude) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.05, (maxLatitude - minLatitude) * 1.6),
            longitudeDelta: max(0.05, (maxLongitude - minLongitude) * 1.6)
        )
        return MKCoordinateRegion(center: center, span: span)
    }
}
