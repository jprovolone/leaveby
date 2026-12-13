import Combine
import Foundation

/// A route the user keeps: where it starts, the stops with their times, where it ends, and the
/// route picked for each drive. The time is not saved, so a saved route is planned for whenever
/// the user opens it.
struct SavedRoute: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var name: String
    var start: Place
    /// True when the start was the user's location at the time. It is looked up again on load.
    var startIsCurrentLocation: Bool
    var stops: [Stop]
    var destination: Place
    var routeChoices: [String: String]

    /// "Home to Work", with the number of stops when there are any.
    var summary: String {
        let ends = "\(start.name) to \(destination.name)"
        switch stops.count {
        case 0: return ends
        case 1: return ends + " · 1 stop"
        default: return ends + " · \(stops.count) stops"
        }
    }
}

enum SavedRouteRules {

    static let currentLocationName = "Current Location"

    /// The name offered when saving: the destination, or "Start to Destination" when there is room to say more.
    static func suggestedName(start: Place, destination: Place) -> String {
        if start.name == currentLocationName { return "To \(destination.name)" }
        return "\(start.name) to \(destination.name)"
    }

    static func makeRoute(name: String, trip: Trip) -> SavedRoute {
        SavedRoute(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            start: trip.start,
            startIsCurrentLocation: trip.start.name == currentLocationName,
            stops: trip.stops,
            destination: trip.destination,
            routeChoices: trip.routeChoices
        )
    }
}

/// The saved routes, kept on the device.
@MainActor
final class SavedRouteStore: ObservableObject {

    static let shared = SavedRouteStore()

    /// Newest first.
    @Published private(set) var routes: [SavedRoute] = []

    private let defaults: UserDefaults
    private let storageKey = "savedRoutes.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey),
           let stored = try? JSONDecoder().decode([SavedRoute].self, from: data) {
            routes = stored
        }
    }

    /// Adds a route. Saving under a name that already exists replaces that route.
    func save(_ route: SavedRoute) {
        guard !route.name.isEmpty else { return }
        routes.removeAll { $0.name.caseInsensitiveCompare(route.name) == .orderedSame }
        routes.insert(route, at: 0)
        persist()
    }

    func delete(at offsets: IndexSet) {
        routes.remove(atOffsets: offsets)
        persist()
    }

    func delete(_ id: UUID) {
        routes.removeAll { $0.id == id }
        persist()
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(routes) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
