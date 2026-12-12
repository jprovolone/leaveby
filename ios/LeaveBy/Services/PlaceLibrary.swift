import Combine
import CoreLocation
import Foundation

/// What kind of saved place this is. It picks the icon and colour.
enum PlaceKind: String, Codable, Hashable, Sendable {
    case home
    case work
    case pin

    var symbol: String {
        switch self {
        case .home: return "house.fill"
        case .work: return "briefcase.fill"
        case .pin: return "mappin"
        }
    }
}

/// A place the user keeps in Places.
struct SavedPlace: Identifiable, Hashable, Codable, Sendable {
    var id = UUID()
    var kind: PlaceKind
    var place: Place

    /// "Home" and "Work" read better than the street address under a round icon.
    var title: String {
        switch kind {
        case .home: return "Home"
        case .work: return "Work"
        case .pin: return place.name
        }
    }
}

/// The list rules, apart from storage so tests can reach them.
enum PlaceListRules {

    static let recentLimit = 12

    /// Two places count as the same when they are within about ten metres of each other.
    static func key(_ place: Place) -> String {
        String(format: "%.4f,%.4f", place.latitude, place.longitude)
    }

    /// Puts `place` first and drops any earlier copy, keeping at most `limit`.
    static func inserting(_ place: Place, into recents: [Place], limit: Int = recentLimit) -> [Place] {
        var list = recents.filter { key($0) != key(place) }
        list.insert(place, at: 0)
        return Array(list.prefix(limit))
    }

    /// Whether a place is worth remembering. "Current Location" changes every time, so it is not.
    static func isRememberable(_ place: Place) -> Bool {
        place.name != "Current Location" && !place.name.trimmingCharacters(in: .whitespaces).isEmpty
    }
}

/// The user's own Places and Recents. Apple Maps keeps its favorites and history private, so
/// LeaveBy cannot read them, and iOS does not expose the user's contact card. This is LeaveBy's own
/// list: Home and Work the user sets once, plus any places they save.
@MainActor
final class PlaceLibrary: ObservableObject {

    static let shared = PlaceLibrary()

    @Published private(set) var favorites: [SavedPlace] = []
    @Published private(set) var recents: [Place] = []
    @Published private(set) var home: Place? = nil
    @Published private(set) var work: Place? = nil

    private let defaults: UserDefaults
    private let storageKey = "placeLibrary.v1"

    private struct Stored: Codable {
        var favorites: [SavedPlace]
        var recents: [Place]
        var home: Place? = nil
        var work: Place? = nil
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            favorites = stored.favorites
            recents = stored.recents
            home = stored.home
            work = stored.work
        }
    }

    /// Home and Work first when set, then the places the user saved.
    var places: [SavedPlace] {
        var list: [SavedPlace] = []
        if let home { list.append(SavedPlace(kind: .home, place: home)) }
        if let work { list.append(SavedPlace(kind: .work, place: work)) }
        return list + favorites
    }

    /// Home or Work, set by the user. Passing nil clears it.
    func set(_ kind: PlaceKind, to place: Place?) {
        let named = place.map { Place(name: kind == .home ? "Home" : "Work", address: $0.address.isEmpty ? $0.name : $0.address, latitude: $0.latitude, longitude: $0.longitude) }
        switch kind {
        case .home: home = named
        case .work: work = named
        case .pin: return
        }
        save()
    }

    func isSaved(_ place: Place) -> Bool {
        places.contains { PlaceListRules.key($0.place) == PlaceListRules.key(place) }
    }

    func addFavorite(_ place: Place, kind: PlaceKind = .pin) {
        guard !isSaved(place) else { return }
        favorites.append(SavedPlace(kind: kind, place: place))
        save()
    }

    func removeFavorite(_ id: UUID) {
        favorites.removeAll { $0.id == id }
        save()
    }

    func recordRecent(_ place: Place) {
        guard PlaceListRules.isRememberable(place) else { return }
        recents = PlaceListRules.inserting(place, into: recents)
        save()
    }

    func removeRecent(_ place: Place) {
        recents.removeAll { PlaceListRules.key($0) == PlaceListRules.key(place) }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Stored(favorites: favorites, recents: recents, home: home, work: work)) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
