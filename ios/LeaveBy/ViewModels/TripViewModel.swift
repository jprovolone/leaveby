import Foundation
import Combine

/// Owns everything the LeaveBy UI edits, plus the plan the engine produces.
///
/// Views call `calculate()` whenever the trip inputs change and read `plan` to
/// show the leave time. Nothing here imports SwiftUI, so the class stays easy
/// to test and to reuse.
@MainActor
final class TripViewModel: ObservableObject {

    /// Where the trip starts. Nil until the user chooses a place.
    @Published var start: Place?
    /// Stops between the start and the destination, in visit order.
    @Published var stops: [Stop] = []
    /// Where the trip ends. Nil until the user chooses a place.
    @Published var destination: Place?
    /// Whether `time` is when you leave or when you must arrive.
    @Published var mode: TimeMode = .arriveBy
    /// The time the user pinned down. Includes the day.
    @Published var time: Date
    /// Which route the user picked for each drive, by road name. See `Trip.routeChoices`.
    @Published var routeChoices: [String: String] = [:]
    /// The latest plan. Nil while the trip is incomplete or the last try failed.
    @Published private(set) var plan: Plan?
    /// True while RouteEngine is working.
    @Published private(set) var isCalculating = false
    /// Message from the last failure, shown in the sheet.
    @Published var errorMessage: String?

    /// How drive times are produced. Injected so demo mode and tests can fake it.
    let provider: TravelTimeProvider

    /// Counts calculations so a slow, out of date result can be ignored.
    private var generation = 0

    init(provider: TravelTimeProvider) {
        self.provider = provider
        self.time = TripViewModel.defaultTime(for: .arriveBy)
    }

    /// The same as `init(provider:)` with a trip already filled in. Used by demo mode.
    convenience init(provider: TravelTimeProvider, trip: Trip) {
        self.init(provider: provider)
        load(trip)
    }

    // MARK: Inputs

    /// The trip the engine can plan. Nil until both ends are known.
    var trip: Trip? {
        guard let start = start, let destination = destination else { return nil }
        return Trip(start: start, stops: stops, destination: destination, mode: mode, time: time, routeChoices: routeChoices)
    }

    /// True when there is enough information to produce a plan.
    var isReady: Bool { trip != nil }

    /// Default time for a mode. Leave at starts at the next five minutes, today.
    static func defaultTime(for mode: TimeMode, now: Date = Date(), calendar: Calendar = .current) -> Date {
        switch mode {
        case .arriveBy:
            return defaultArriveBy(now: now, calendar: calendar)
        case .leaveAt:
            let minute = calendar.component(.minute, from: now)
            let add = 5 - (minute % 5)
            let rounded = calendar.date(byAdding: .minute, value: add, to: now) ?? now
            return calendar.date(bySetting: .second, value: 0, of: rounded) ?? rounded
        }
    }

    /// Default arrive by: the next whole hour from now, plus one more hour.
    /// At 2:23 pm this gives 4:00 pm, so the default is never in the past.
    static func defaultArriveBy(now: Date = Date(), calendar: Calendar = .current) -> Date {
        var components = calendar.dateComponents([.year, .month, .day, .hour], from: now)
        components.minute = 0
        components.second = 0
        let topOfHour = calendar.date(from: components) ?? now
        let nextWholeHour = calendar.date(byAdding: .hour, value: 1, to: topOfHour) ?? topOfHour.addingTimeInterval(3_600)
        return calendar.date(byAdding: .hour, value: 1, to: nextWholeHour) ?? nextWholeHour.addingTimeInterval(3_600)
    }

    /// Replaces the whole trip at once. Used by demo mode today, saved trips later.
    func load(_ trip: Trip) {
        start = trip.start
        stops = trip.stops
        destination = trip.destination
        mode = trip.mode
        time = trip.time
        routeChoices = trip.routeChoices
    }

    /// Fills in a saved route. The time and the Leave at / Arrive by choice stay as they are.
    func apply(_ route: SavedRoute) {
        start = route.start
        stops = route.stops
        destination = route.destination
        routeChoices = route.routeChoices
        errorMessage = nil
    }

    /// Uses another of the routes offered for one drive. The plan is recalculated, so the leave time follows.
    func chooseRoute(_ index: Int, for leg: Leg) {
        guard leg.options.indices.contains(index) else { return }
        let name = leg.options[index].name
        guard !name.isEmpty else { return }
        routeChoices[leg.key] = name
    }

    // MARK: Planning

    /// Asks the engine for a plan. Safe to call often: only the newest answer is kept,
    /// so a slow result from an older trip can never overwrite a newer one.
    func calculate() async {
        guard let trip = trip else {
            generation += 1
            isCalculating = false
            plan = nil
            return
        }

        generation += 1
        let token = generation
        isCalculating = true
        errorMessage = nil

        do {
            let result = try await RouteEngine.plan(for: trip, provider: provider)
            guard token == generation else { return }
            plan = result
            isCalculating = false
        } catch {
            guard token == generation else { return }
            // A newer trip replaced this one, so the failure is not worth reporting.
            if Task.isCancelled {
                isCalculating = false
                return
            }
            plan = nil
            errorMessage = error.localizedDescription
            isCalculating = false
        }
    }

    /// Uses the device location as the start. Keeps the old start when it fails.
    func useCurrentLocationAsStart(using location: LocationService) async {
        if let place = await location.requestCurrentPlace() {
            start = place
            errorMessage = nil
        } else {
            errorMessage = "Could not get your current location."
        }
    }

    /// Makes the current location the start when no start has been chosen yet.
    /// Quiet on purpose: with no permission or no fix the start stays empty and no error shows.
    func defaultStartToCurrentLocation(using location: LocationService) async {
        guard start == nil else { return }
        guard let place = await location.requestCurrentPlace() else { return }
        if start == nil { start = place }
    }

    func clearError() {
        errorMessage = nil
    }

    // MARK: Stops

    /// Position of a stop in the trip, counting from 1.
    func number(of stop: Stop) -> Int {
        (stops.firstIndex(of: stop) ?? 0) + 1
    }

    func addStop(_ place: Place) {
        stops.append(Stop(place: place))
    }

    func replaceStop(id: UUID, with place: Place) {
        guard let index = stops.firstIndex(where: { $0.id == id }) else { return }
        stops[index].place = place
    }

    /// Handles the list's swipe to delete, highest index first so the offsets stay valid.
    func removeStops(at offsets: IndexSet) {
        for index in offsets.sorted(by: >) where stops.indices.contains(index) {
            stops.remove(at: index)
        }
    }

    /// Handles the list's drag to reorder.
    func moveStops(from source: IndexSet, to destination: Int) {
        guard !source.isEmpty else { return }

        let moving = source.sorted().filter { stops.indices.contains($0) }.map { stops[$0] }
        let removedBeforeDestination = source.filter { $0 < destination }.count

        for index in source.sorted(by: >) where stops.indices.contains(index) {
            stops.remove(at: index)
        }

        let target = min(max(destination - removedBeforeDestination, 0), stops.count)
        stops.insert(contentsOf: moving, at: target)
    }
}

/// Number and time formatting shared by the views, so every screen reads the same way.
enum TripFormat {

    /// Local clock time with no date, for example "7:42 AM".
    static func clockTime(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// Whole minutes, rounded, never negative.
    static func minutes(_ interval: TimeInterval) -> Int {
        max(0, Int((interval / 60).rounded()))
    }

    /// Headline detail line: total driving, time spent at stops, and the deadline.
    static func summary(_ plan: Plan) -> String {
        var parts = ["\(minutes(plan.totalTravelTime)) min drive"]
        let dwell = minutes(plan.totalDwell)
        if dwell > 0 {
            parts.append("\(dwell) min at stops")
        }
        switch plan.mode {
        case .arriveBy: parts.append("arrive by \(clockTime(plan.arriveBy))")
        case .leaveAt: parts.append("arrive \(clockTime(plan.arriveBy))")
        }
        return parts.joined(separator: ", ")
    }
}
