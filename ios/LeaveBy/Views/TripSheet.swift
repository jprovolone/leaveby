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

/// The always open bottom sheet.
///
/// Top to bottom: a hero header (the one answer, readable at the smallest detent), the
/// time card (leave at or arrive by, with the day), the route (start, stops, destination)
/// and the timeline. The header sits outside the `List` so it stays put while you scroll.
struct TripSheet: View {

    @ObservedObject var model: TripViewModel
    @ObservedObject var search: PlaceSearch
    @ObservedObject var location: LocationService

    @State private var editing: EditField? = nil

    var body: some View {
        VStack(spacing: 0) {
            header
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
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let plan = model.plan {
                    Text(heroCaption(for: plan))
                        .font(.footnote.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)

                    Text(TripFormat.clockTime(heroTime(for: plan)))
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                        .contentTransition(.numericText())
                        .accessibilityIdentifier("leaveAtLabel")

                    Text(TripFormat.summary(plan))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    if plan.isLate() {
                        Label("Already past. Pick a later time.", systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                } else {
                    Text("LeaveBy")
                        .font(.system(size: 34, weight: .bold, design: .rounded))

                    Text(statusLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            openInMapsButton
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    /// The small label above the big time.
    private func heroCaption(for plan: Plan) -> String {
        switch plan.mode {
        case .arriveBy: return "Leave at"
        case .leaveAt: return "Arrive at"
        }
    }

    /// The big time: the answer, which is the end the user did not pin down.
    private func heroTime(for plan: Plan) -> Date {
        switch plan.mode {
        case .arriveBy: return plan.leaveAt
        case .leaveAt: return plan.arriveBy
        }
    }

    /// Hands the trip to Apple Maps. It sits in the header so it stays reachable at the smallest detent.
    private var openInMapsButton: some View {
        Button {
            if let trip = model.trip {
                MapsLauncher.open(trip)
            }
        } label: {
            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.title2)
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .accessibilityLabel("Open route in Apple Maps")
        .accessibilityIdentifier("openInMapsButton")
        .disabled(model.trip == nil)
    }

    private var statusLine: String {
        if model.isCalculating {
            return "Working out your times."
        }
        if !model.isReady {
            return "Add a start and a destination."
        }
        return "No plan for this trip yet."
    }

    // MARK: List

    private var tripList: some View {
        List {
            timeSection
            routeSection

            if let message = model.errorMessage {
                Section {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)

                    Button("Dismiss") {
                        model.clearError()
                    }
                }
            }

            if let plan = model.plan {
                Section {
                    ResultsView(plan: plan)
                } header: {
                    Text("Timeline")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    // MARK: Time

    /// Leave at / Arrive by, like Apple Maps, plus the day and time. Defaults to today.
    private var timeSection: some View {
        Section {
            Picker("When", selection: $model.mode) {
                ForEach(TimeMode.allCases, id: \.self) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("timeModePicker")
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))

            DatePicker(
                model.mode.title,
                selection: $model.time,
                displayedComponents: [.date, .hourAndMinute]
            )
            .accessibilityIdentifier("arriveByPicker")

            Button {
                model.time = TripViewModel.defaultTime(for: model.mode)
            } label: {
                Label(model.mode == .leaveAt ? "Leave now" : "Reset to the next hour", systemImage: "arrow.counterclockwise")
            }
            .font(.subheadline)
        } footer: {
            Text(model.mode == .arriveBy
                 ? "LeaveBy works back from this time, using the traffic expected then."
                 : "LeaveBy works forward from this time, using the traffic expected then.")
        }
    }

    // MARK: Route

    private var routeSection: some View {
        Section {
            placeRow(
                systemImage: "location.circle.fill",
                tint: .blue,
                caption: "From",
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
                    .font(.subheadline)
            }
            .accessibilityIdentifier("useCurrentLocationButton")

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
                    .font(.body.weight(.semibold))
            }
            .accessibilityIdentifier("addStopButton")

            placeRow(
                systemImage: "flag.checkered.circle.fill",
                tint: .red,
                caption: "To",
                place: model.destination,
                placeholder: "Choose a destination"
            ) {
                editing = .destination
            }
            .accessibilityIdentifier("destinationRow")
        } header: {
            HStack {
                Text("Route")
                Spacer()
                if !model.stops.isEmpty {
                    EditButton()
                        .font(.subheadline)
                }
            }
        }
    }

    private func placeRow(
        systemImage: String,
        tint: Color,
        caption: String,
        place: Place?,
        placeholder: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.title2)
                    .foregroundStyle(tint)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(caption)
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)

                    Text(place?.name ?? placeholder)
                        .font(.body.weight(place == nil ? .regular : .semibold))
                        .foregroundStyle(place == nil ? Color.secondary : Color.primary)

                    if let address = place?.address, !address.isEmpty {
                        Text(address)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 2)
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
