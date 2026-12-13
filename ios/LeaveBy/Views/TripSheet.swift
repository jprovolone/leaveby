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

/// The three pages of the sheet.
enum SheetTab: String, CaseIterable, Identifiable {
    case trip
    case stops
    case timeline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trip: return "Trip"
        case .stops: return "Stops"
        case .timeline: return "Timeline"
        }
    }

    var systemImage: String {
        switch self {
        case .trip: return "mappin.and.ellipse"
        case .stops: return "list.number"
        case .timeline: return "clock.fill"
        }
    }

}

/// The always open bottom sheet.
///
/// Top to bottom: a hero card (the one answer, readable at the smallest detent), a tab bar,
/// and the page for the chosen tab. Trip holds the start, the destination and the time,
/// Stops holds the stops, Timeline shows the result. Tap a tab, or swipe sideways on the
/// Trip and Timeline pages. The Stops page does not take sideways swipes because its rows
/// use them to delete and reorder.
struct TripSheet: View {

    @ObservedObject var model: TripViewModel
    @ObservedObject var search: PlaceSearch
    @ObservedObject var location: LocationService

    @State private var tab: SheetTab = .trip
    @State private var editing: EditField? = nil
    @State private var typedTime = ""
    @State private var typedTimeFailed = false
    @FocusState private var timeFieldFocused: Bool
    @State private var chooseMapsApp = false
    @State private var reminderMessage: String? = nil
    @State private var showCalendar = false
    @ObservedObject private var savedRoutes = SavedRouteStore.shared
    @State private var showSavedRoutes = false
    @State private var askRouteName = false
    @State private var routeName = ""

    var body: some View {
        VStack(spacing: 0) {
            header
            tabBar
            errorBanner
            page
        }
        .tint(Brand.blue)
        .sheet(item: $editing) { field in
            PlaceSearchSheet(
                search: search,
                region: searchRegion,
                origin: location.current?.coordinate ?? model.start?.coordinate
            ) { place in
                apply(place, to: field)
                editing = nil
            }
        }
        .sheet(isPresented: $showSavedRoutes) {
            SavedRoutesSheet(store: savedRoutes) { route in
                use(route)
            }
        }
        .alert("Save this route", isPresented: $askRouteName) {
            TextField("Name", text: $routeName)
            Button("Save") { saveCurrentRoute() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Saves the start, stops and the routes you picked. Not the time.")
        }
        .sheet(isPresented: $showCalendar) {
            CalendarEventsSheet(model: model, location: location)
        }
        .sensoryFeedback(.success, trigger: model.plan)
        .confirmationDialog("Open route in", isPresented: $chooseMapsApp, titleVisibility: .visible) {
            ForEach(MapsApp.allCases) { app in
                Button(app.title) {
                    if let trip = model.trip {
                        MapsLauncher.open(trip, in: app)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Reminder", isPresented: reminderAlertShown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(reminderMessage ?? "")
        }
    }

    private var reminderAlertShown: Binding<Bool> {
        Binding(
            get: { reminderMessage != nil },
            set: { shown in
                if !shown { reminderMessage = nil }
            }
        )
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let plan = model.plan {
                    HStack(spacing: 8) {
                        Text(heroCaption(for: plan))
                            .font(.footnote.weight(.semibold))
                            .textCase(.uppercase)
                            .foregroundStyle(.secondary)

                        if plan.totalTrafficDelay >= 60 {
                            Text("+\(TripFormat.minutes(plan.totalTrafficDelay)) min traffic")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color(.tertiarySystemFill)))
                        }
                    }

                    Text(TripFormat.clockTime(heroTime(for: plan)))
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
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
                        .foregroundStyle(.primary)

                    Text(statusLine)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(spacing: 8) {
                openInMapsButton
                if let plan = model.plan {
                    reminderButton(for: plan)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(Brand.card)
        )
        .padding(.horizontal, 16)
        .padding(.top, 18)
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

    /// Hands the trip to a maps app. It sits in the hero card so it stays reachable at the smallest detent.
    /// Apple Maps opens straight away. If Google Maps is installed too, it asks which one.
    private var openInMapsButton: some View {
        Button {
            guard let trip = model.trip else { return }
            if MapsLauncher.googleMapsInstalled {
                chooseMapsApp = true
            } else {
                MapsLauncher.open(trip, in: .apple)
            }
        } label: {
            Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                .font(.title3)
                .foregroundStyle(Color.white)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.accentColor))
        }
        .buttonStyle(.plain)
        .opacity(model.trip == nil ? 0.5 : 1)
        .accessibilityLabel("Open route in a maps app")
        .accessibilityIdentifier("openInMapsButton")
        .disabled(model.trip == nil)
    }

    /// One tap to put the leave time in Reminders, at the time or ten minutes before.
    private func reminderButton(for plan: Plan) -> some View {
        Menu {
            Button("Remind me at \(TripFormat.clockTime(plan.leaveAt))") {
                addReminder(minutesBefore: 0)
            }
            Button("Remind me 10 min before") {
                addReminder(minutesBefore: 10)
            }
        } label: {
            Image(systemName: "bell.fill")
                .font(.body)
                .foregroundStyle(Color.accentColor)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color(.tertiarySystemFill)))
        }
        .accessibilityLabel("Add a reminder to leave")
        .accessibilityIdentifier("reminderButton")
    }

    private func addReminder(minutesBefore: Int) {
        guard let trip = model.trip, let plan = model.plan else { return }
        Task {
            do {
                let due = try await ReminderMaker.create(trip: trip, plan: plan, minutesBefore: minutesBefore)
                reminderMessage = "You will get a reminder at \(TripFormat.clockTime(due))."
            } catch {
                reminderMessage = error.localizedDescription
            }
        }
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

    // MARK: Tabs

    private var tabBar: some View {
        HStack(spacing: 8) {
            ForEach(SheetTab.allCases) { item in
                Button {
                    select(item)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.systemImage)
                        Text(item.title)
                        if item == .stops && !model.stops.isEmpty {
                            Text("\(model.stops.count)")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(tab == item ? Color.accentColor : Color.white)
                                .frame(minWidth: 18, minHeight: 18)
                                .background(Circle().fill(tab == item ? Color.white : Color.secondary))
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tab == item ? Color.white : Color.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(tab == item ? Color.accentColor : Color(.tertiarySystemFill)))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab-\(item.rawValue)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func select(_ next: SheetTab) {
        timeFieldFocused = false
        withAnimation(.snappy) {
            tab = next
        }
    }

    /// Moves one tab left or right. Used by the sideways swipe.
    private func step(_ delta: Int) {
        let all = SheetTab.allCases
        guard let index = all.firstIndex(of: tab) else { return }
        let next = index + delta
        guard all.indices.contains(next) else { return }
        select(all[next])
    }

    @ViewBuilder
    private var page: some View {
        Group {
            switch tab {
            case .trip: tripPage
            case .stops: stopsPage
            case .timeline: timelinePage
            }
        }
        .id(tab)
        .transition(.opacity)
        .frame(maxHeight: .infinity)
        .simultaneousGesture(
            DragGesture(minimumDistance: 30).onEnded { value in
                // The Stops rows use sideways swipes themselves.
                guard tab != .stops else { return }
                let across = value.translation.width
                let down = value.translation.height
                guard abs(across) > 60, abs(across) > abs(down) * 2 else { return }
                step(across < 0 ? 1 : -1)
            }
        )
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let message = model.errorMessage {
            HStack(spacing: 8) {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)

                Spacer(minLength: 0)

                Button("Dismiss") {
                    model.clearError()
                }
                .font(.footnote.weight(.semibold))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 6)
        }
    }

    // MARK: Trip page

    private var tripPage: some View {
        List {
            Section {
                placeRow(
                    systemImage: "location.circle.fill",
                    tint: Brand.blue,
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

                placeRow(
                    systemImage: "flag.checkered.circle.fill",
                    tint: Brand.red,
                    caption: "To",
                    place: model.destination,
                    placeholder: "Choose a destination"
                ) {
                    editing = .destination
                }
                .accessibilityIdentifier("destinationRow")

                Button {
                    showCalendar = true
                } label: {
                    Label("Plan from a calendar event", systemImage: "calendar.badge.clock")
                        .font(.subheadline)
                }
                .accessibilityIdentifier("importCalendarButton")

                Button {
                    showSavedRoutes = true
                } label: {
                    Label(savedRoutes.routes.isEmpty ? "Saved routes" : "Saved routes (\(savedRoutes.routes.count))",
                          systemImage: "bookmark")
                        .font(.subheadline)
                }
                .accessibilityIdentifier("savedRoutesButton")

                if let trip = model.trip {
                    Button {
                        routeName = SavedRouteRules.suggestedName(start: trip.start, destination: trip.destination)
                        askRouteName = true
                    } label: {
                        Label("Save this route", systemImage: "bookmark.fill")
                            .font(.subheadline)
                    }
                    .accessibilityIdentifier("saveRouteButton")
                }
            } header: {
                SectionTitle(title: "Where", systemImage: "mappin.and.ellipse")
            }
            .listRowBackground(Brand.card)

            timeSection
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(16)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    /// Leave at / Arrive by, like Apple Maps, plus the day and time. Defaults to today.
    /// The time can be turned with the picker or typed.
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
            .listRowBackground(Brand.card)
            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

            DatePicker(
                model.mode.title,
                selection: $model.time,
                displayedComponents: [.date, .hourAndMinute]
            )
            .accessibilityIdentifier("arriveByPicker")
            .listRowBackground(Brand.card)

            typeTimeRow
                .listRowBackground(Brand.card)

            Button {
                model.time = TripViewModel.defaultTime(for: model.mode)
            } label: {
                Label(model.mode == .leaveAt ? "Leave now" : "Reset to the next hour", systemImage: "arrow.counterclockwise")
            }
            .font(.subheadline)
            .listRowBackground(Brand.card)
        } header: {
            SectionTitle(title: "When", systemImage: "clock.fill")
        } footer: {
            Text(model.mode == .arriveBy
                 ? "LeaveBy works back from this time, using the traffic expected then."
                 : "LeaveBy works forward from this time, using the traffic expected then.")
        }
    }

    /// A text field for people who would rather type 8:30 than spin the picker.
    private var typeTimeRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                Label("Type a time", systemImage: "keyboard")
                    .font(.body)

                Spacer(minLength: 0)

                TextField("8:30", text: $typedTime)
                    .multilineTextAlignment(.trailing)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .focused($timeFieldFocused)
                    .onSubmit {
                        applyTypedTime()
                    }
                    .onChange(of: timeFieldFocused) { _, focused in
                        if !focused && !typedTime.isEmpty {
                            applyTypedTime()
                        }
                    }
                    .frame(maxWidth: 120)
                    .accessibilityIdentifier("typedTimeField")
            }

            if typedTimeFailed {
                Text("Try 8:30, 830p or 17:45.")
                    .font(.caption)
                    .foregroundStyle(Brand.red)
            }
        }
    }

    /// Reads the typed time and puts it on the day already chosen.
    private func applyTypedTime() {
        let text = typedTime.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else {
            typedTimeFailed = false
            return
        }
        if let date = TimeParser.parse(text, on: model.time, like: model.time) {
            model.time = date
            typedTime = ""
            typedTimeFailed = false
            timeFieldFocused = false
        } else {
            typedTimeFailed = true
        }
    }

    // MARK: Stops page

    private var stopsPage: some View {
        List {
            Section {
                if model.stops.isEmpty {
                    Text("No stops yet. Add one and LeaveBy fits the time you spend there into the plan.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .listRowBackground(Brand.card)
                }

                ForEach($model.stops) { $stop in
                    StopRow(number: model.number(of: stop), stop: $stop)
                }
                .onMove { source, destination in
                    model.moveStops(from: source, to: destination)
                }
                .onDelete { offsets in
                    model.removeStops(at: offsets)
                }
                .listRowBackground(Brand.card)

                Button {
                    editing = .newStop
                } label: {
                    Label("Add stop", systemImage: "plus.circle.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .accessibilityIdentifier("addStopButton")
                .listRowBackground(Brand.card)
            } header: {
                HStack {
                    SectionTitle(title: "Stops", systemImage: "list.number")
                    Spacer()
                    if !model.stops.isEmpty {
                        EditButton()
                            .font(.subheadline)
                            .textCase(nil)
                    }
                }
            } footer: {
                Text("Swipe a stop to delete it, or tap Edit to reorder.")
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(16)
        .scrollContentBackground(.hidden)
    }

    // MARK: Timeline page

    private var timelinePage: some View {
        List {
            if let plan = model.plan {
                Section {
                    trafficSummaryRow(plan)
                        .listRowBackground(Brand.card)

                    ResultsView(plan: plan) { leg, index in
                        model.chooseRoute(index, for: leg)
                    }
                        .listRowBackground(Brand.card)
                } header: {
                    SectionTitle(title: "Timeline", systemImage: "clock.fill")
                }
            } else {
                Section {
                    Text(model.isCalculating ? "Working out your times." : "Add a start and a destination on the Trip tab to see the timeline.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .listRowBackground(Brand.card)
                } header: {
                    SectionTitle(title: "Timeline", systemImage: "clock.fill")
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(16)
        .scrollContentBackground(.hidden)
    }

    /// One line above the timeline: how much traffic adds over the whole trip.
    private func trafficSummaryRow(_ plan: Plan) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "car.fill")
                .foregroundStyle(.secondary)

            if plan.totalTrafficDelay >= 60 {
                Text("Traffic adds \(TripFormat.minutes(plan.totalTrafficDelay)) min in total")
                    .font(.subheadline.weight(.semibold))
            } else if plan.legs.contains(where: { $0.freeFlowTime != nil }) {
                Text("Roads look clear")
                    .font(.subheadline.weight(.semibold))
            } else {
                Text("Traffic delay unavailable")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: Place row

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
                        .foregroundStyle(tint)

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
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Saved routes

    private func saveCurrentRoute() {
        guard let trip = model.trip else { return }
        savedRoutes.save(SavedRouteRules.makeRoute(name: routeName, trip: trip))
    }

    /// Loads a saved route. A start that was the user's location is looked up again, keeping
    /// the same id so the routes picked for the first drive still match.
    private func use(_ route: SavedRoute) {
        model.apply(route)
        tab = .trip
        guard route.startIsCurrentLocation else { return }
        Task {
            if let here = await location.requestCurrentPlace() {
                model.start = Place(id: route.start.id, name: here.name, address: here.address,
                                    latitude: here.latitude, longitude: here.longitude)
            }
        }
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
