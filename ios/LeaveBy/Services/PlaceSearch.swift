import Combine
import Contacts
import CoreLocation
import Foundation
import MapKit

/// One row in the search suggestion list.
///
/// `MKLocalSearchCompletion` is a reference type that is not safe to compare or hash, so
/// identity here is the visible text, and the source rides along to be resolved later.
struct Suggestion: Identifiable, Hashable {

    /// Which part of the sheet a suggestion belongs to. Contact rows are listed first.
    enum Kind: Hashable {
        case contacts
        case places
    }

    /// Where a suggestion came from, and so how it becomes a `Place`.
    enum Source {
        /// A MapKit type ahead completion.
        case completion(MKLocalSearchCompletion)
        /// A postal address saved on a contact, as one line of formatted text.
        case contact(address: String)
    }

    let id = UUID()
    let title: String
    let subtitle: String
    let source: Source
    let kind: Kind

    static func == (lhs: Suggestion, rhs: Suggestion) -> Bool {
        lhs.title == rhs.title && lhs.subtitle == rhs.subtitle && lhs.kind == rhs.kind
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(title)
        hasher.combine(subtitle)
        hasher.combine(kind)
    }
}

/// A contact name with one of its postal addresses, ready to become a suggestion.
///
/// Plain values, so a lookup can hand them back from outside the main actor.
private struct ContactMatch: Sendable {
    /// The contact's full name, used as the suggestion title.
    let name: String
    /// One line of formatted address, used as the search text when resolving.
    let address: String
    /// The address with its label in front, such as "Home, 1 Main St", for the subtitle.
    let subtitle: String
}

/// Finds people in the user's Contacts whose name matches what has been typed.
private enum ContactLookup {

    /// A name needs a couple of characters before a lookup is worth doing.
    static let minimumQueryLength = 2

    /// The fields a lookup reads. Reading a field that was not fetched would crash.
    private static let keys: [CNKeyDescriptor] = [
        CNContactGivenNameKey as CNKeyDescriptor,
        CNContactFamilyNameKey as CNKeyDescriptor,
        CNContactNicknameKey as CNKeyDescriptor,
        CNContactOrganizationNameKey as CNKeyDescriptor,
        CNContactPostalAddressesKey as CNKeyDescriptor
    ]

    /// True only with full access. Limited access counts as no access, so the search
    /// quietly stays a map search.
    static var isAuthorized: Bool {
        CNContactStore.authorizationStatus(for: .contacts) == .authorized
    }

    /// One match per postal address, in the order Contacts returns the people.
    ///
    /// This runs off the main actor, because an address book can be large.
    static func matches(for query: String) async -> [ContactMatch] {
        guard isAuthorized else { return [] }

        let store = CNContactStore()
        let predicate = CNContact.predicateForContacts(matchingName: query)
        guard let contacts = try? store.unifiedContacts(matching: predicate, keysToFetch: keys) else {
            return []
        }
        return contacts.flatMap { matches(for: $0) }
    }

    private static func matches(for contact: CNContact) -> [ContactMatch] {
        let name = displayName(of: contact)
        guard !name.isEmpty else { return [] }

        return contact.postalAddresses.compactMap { labeled in
            let address = formattedAddress(labeled.value)
            guard !address.isEmpty else { return nil }
            return ContactMatch(
                name: name,
                address: address,
                subtitle: subtitle(for: address, label: labeled.label)
            )
        }
    }

    /// Given name and family name, falling back to the nickname and then the company.
    private static func displayName(of contact: CNContact) -> String {
        let nameParts = [contact.givenName, contact.familyName]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let fullName = nameParts.joined(separator: " ")
        if !fullName.isEmpty { return fullName }

        let nickname = contact.nickname.trimmingCharacters(in: .whitespaces)
        if !nickname.isEmpty { return nickname }

        return contact.organizationName.trimmingCharacters(in: .whitespaces)
    }

    /// A postal address as one line, such as "1 Main St, Nashville TN 37201, United States".
    private static func formattedAddress(_ address: CNPostalAddress) -> String {
        let lines = CNPostalAddressFormatter.string(from: address, style: .mailingAddress)
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: ", ")
    }

    /// The address with the contact's own label in front of it, when it has one.
    private static func subtitle(for address: String, label: String?) -> String {
        guard let label, !label.isEmpty else { return address }
        let readable = CNLabeledValue<CNPostalAddress>.localizedString(forLabel: label)
            .trimmingCharacters(in: .whitespaces)
        guard !readable.isEmpty else { return address }
        return "\(readable), \(address)"
    }
}

/// Type-ahead place search, backed by `MKLocalSearchCompleter`, with people from the
/// user's Contacts offered above the map results.
@MainActor
final class PlaceSearch: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {

    /// What the user has typed. Setting it drives the completer.
    @Published var query: String = "" {
        didSet { applyQuery() }
    }

    /// Suggestions to show, contact rows first and map completions after them.
    @Published private(set) var suggestions: [Suggestion] = []

    private let completer = MKLocalSearchCompleter()

    /// Only used to ask for permission. Lookups make their own store off the main actor.
    private let contactStore = CNContactStore()

    /// True once the Contacts prompt has been shown, whichever way it was answered.
    private var didRequestContactAccess = false

    /// True when contact rows can be offered.
    private var contactAccessGranted = false

    private var contactSuggestions: [Suggestion] = []
    private var mapSuggestions: [Suggestion] = []

    /// One lookup at a time, so a slow answer cannot land on a newer query.
    private var contactLookupTask: Task<Void, Never>? = nil

    /// The region suggestions are biased towards, normally where the user is.
    var region: MKCoordinateRegion {
        get { completer.region }
        set { completer.region = newValue }
    }

    /// An optional bias towards the area of the current trip, for callers that have one
    /// but would rather set it than call `setRegion`. Callers may ignore it.
    var regionHint: MKCoordinateRegion? {
        didSet {
            if let regionHint {
                completer.region = regionHint
            }
        }
    }

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest, .query]
    }

    /// Bias suggestions towards this region.
    func setRegion(_ region: MKCoordinateRegion) {
        completer.region = region
    }

    // MARK: - Contacts

    /// Asks for Contacts access the first time the search sheet is used.
    ///
    /// Denied, restricted and limited access all just mean no contact rows, so the field
    /// keeps working as a plain map search.
    func requestContactAccessIfNeeded() async {
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined, !didRequestContactAccess {
            didRequestContactAccess = true
            // The answer is not needed here, because the status is read again just below.
            _ = try? await contactStore.requestAccess(for: .contacts)
        }

        contactAccessGranted = ContactLookup.isAuthorized
        if contactAccessGranted {
            // The sheet can already have a query typed into it by now.
            applyQuery()
        }
    }

    /// Turn a suggestion into a real `Place`.
    func resolve(_ suggestion: Suggestion) async throws -> Place {
        switch suggestion.source {
        case .completion(let completion):
            let request = MKLocalSearch.Request(completion: completion)
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else {
                throw RouteError.underlying("Place not found")
            }
            let placemark = item.placemark
            let coordinate = placemark.coordinate
            let fallback = suggestion.subtitle.isEmpty ? suggestion.title : suggestion.subtitle
            return Place(
                name: item.name ?? suggestion.title,
                address: Self.formattedAddress(placemark: placemark, fallback: fallback),
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )

        case .contact(address: let address):
            // CLGeocoder is deprecated on iOS 26, so the saved address is searched as a place.
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = address
            let response = try await MKLocalSearch(request: request).start()
            guard let item = response.mapItems.first else {
                throw RouteError.underlying("Place not found")
            }
            let coordinate = item.placemark.coordinate
            return Place(
                name: suggestion.title,
                address: address,
                latitude: coordinate.latitude,
                longitude: coordinate.longitude
            )
        }
    }

    // MARK: - Suggestions

    private func applyQuery() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmed.isEmpty {
            completer.queryFragment = ""
            mapSuggestions = []
            setContactSuggestions([])
            return
        }

        completer.queryFragment = trimmed

        guard contactAccessGranted, trimmed.count >= ContactLookup.minimumQueryLength else {
            setContactSuggestions([])
            return
        }

        scheduleContactLookup(for: trimmed)
    }

    /// Looks people up after a short pause, so a burst of typing causes one lookup.
    private func scheduleContactLookup(for typed: String) {
        contactLookupTask?.cancel()
        contactLookupTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }

            let matches = await ContactLookup.matches(for: typed)
            guard !Task.isCancelled else { return }

            self.setContactSuggestions(matches)
        }
    }

    private func setContactSuggestions(_ matches: [ContactMatch]) {
        contactSuggestions = matches.map { match in
            Suggestion(
                title: match.name,
                subtitle: match.subtitle,
                source: .contact(address: match.address),
                kind: .contacts
            )
        }
        rebuildSuggestions()
    }

    /// Contact rows first, so they sit above the map completions in the sheet.
    private func rebuildSuggestions() {
        suggestions = contactSuggestions + mapSuggestions
    }

    /// Reads the completer's current results. Always called on the main actor.
    private func refreshMapSuggestions() {
        mapSuggestions = completer.results.map { completion in
            Suggestion(
                title: completion.title,
                subtitle: completion.subtitle,
                source: .completion(completion),
                kind: .places
            )
        }
        rebuildSuggestions()
    }

    private static func formattedAddress(placemark: MKPlacemark, fallback: String) -> String {
        var parts: [String] = []
        if let name = placemark.name, !name.isEmpty {
            parts.append(name)
        }
        if let locality = placemark.locality, !locality.isEmpty, locality != placemark.name {
            parts.append(locality)
        }
        if let area = placemark.administrativeArea, !area.isEmpty {
            parts.append(area)
        }
        if let code = placemark.postalCode, !code.isEmpty {
            parts.append(code)
        }
        if let country = placemark.country, !country.isEmpty {
            parts.append(country)
        }
        if parts.isEmpty {
            if let title = placemark.title, !title.isEmpty {
                return title
            }
            return fallback
        }
        return parts.joined(separator: ", ")
    }

    // MARK: - MKLocalSearchCompleterDelegate

    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        Task { @MainActor in
            self.refreshMapSuggestions()
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.mapSuggestions = []
            self.rebuildSuggestions()
        }
    }
}
