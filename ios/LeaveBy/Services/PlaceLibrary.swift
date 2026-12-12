import Combine
import Contacts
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

/// Home and Work as written on the user's own contact card.
private struct CardAddress: Sendable {
    let kind: PlaceKind
    let address: String
}

private enum MyCardReader {

    static func addresses() -> [CardAddress] {
        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [CNContactPostalAddressesKey as CNKeyDescriptor]
        guard let me = try? store.unifiedMeContactWithKeys(toFetch: keys) else { return [] }

        var found: [CardAddress] = []
        for labeled in me.postalAddresses {
            let kind: PlaceKind
            switch labeled.label {
            case CNLabelHome: kind = .home
            case CNLabelWork: kind = .work
            default: continue
            }
            guard !found.contains(where: { $0.kind == kind }) else { continue }
            let text = CNPostalAddressFormatter.string(from: labeled.value, style: .mailingAddress)
                .replacingOccurrences(of: "\n", with: ", ")
            if !text.isEmpty { found.append(CardAddress(kind: kind, address: text)) }
        }
        return found
    }
}

/// The user's own Places and Recents. Apple Maps keeps its favorites and history private, so
/// LeaveBy cannot read them. This is LeaveBy's own list, plus Home and Work from the contact card.
@MainActor
final class PlaceLibrary: ObservableObject {

    static let shared = PlaceLibrary()

    @Published private(set) var favorites: [SavedPlace] = []
    @Published private(set) var recents: [Place] = []
    @Published private(set) var cardPlaces: [SavedPlace] = []

    private let defaults: UserDefaults
    private let storageKey = "placeLibrary.v1"

    private struct Stored: Codable {
        var favorites: [SavedPlace]
        var recents: [Place]
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: storageKey),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            favorites = stored.favorites
            recents = stored.recents
        }
    }

    /// Home and Work from the contact card first, then the places the user saved.
    var places: [SavedPlace] {
        var seen = Set<String>()
        var list: [SavedPlace] = []
        for item in cardPlaces + favorites {
            let key = PlaceListRules.key(item.place)
            if seen.insert(key).inserted { list.append(item) }
        }
        return list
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

    /// Reads Home and Work from the user's contact card, when Contacts access is already granted.
    func loadMyCard() async {
        guard cardPlaces.isEmpty,
              CNContactStore.authorizationStatus(for: .contacts) == .authorized else { return }
        let found = await Task.detached { MyCardReader.addresses() }.value

        var result: [SavedPlace] = []
        for item in found {
            guard let placemark = try? await CLGeocoder().geocodeAddressString(item.address).first,
                  let coordinate = placemark.location?.coordinate else { continue }
            let place = Place(
                name: item.kind == .home ? "Home" : "Work",
                address: item.address,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
            result.append(SavedPlace(kind: item.kind, place: place))
        }
        cardPlaces = result
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Stored(favorites: favorites, recents: recents)) else { return }
        defaults.set(data, forKey: storageKey)
    }
}
