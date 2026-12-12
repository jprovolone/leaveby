import Combine
import CoreLocation
import Foundation
import MapKit

/// One row in the search suggestion list.
///
/// `MKLocalSearchCompletion` is a reference type that is not safe to compare or hash, so
/// identity here is the visible text, and the completion rides along to be resolved later.
struct Suggestion: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let subtitle: String
    let completion: MKLocalSearchCompletion

    static func == (lhs: Suggestion, rhs: Suggestion) -> Bool {
        lhs.title == rhs.title && lhs.subtitle == rhs.subtitle
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(title)
        hasher.combine(subtitle)
    }
}

/// Type-ahead place search, backed by `MKLocalSearchCompleter`.
@MainActor
final class PlaceSearch: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {

    /// What the user has typed. Setting it drives the completer.
    @Published var query: String = "" {
        didSet { applyQuery() }
    }

    @Published private(set) var suggestions: [Suggestion] = []

    private let completer = MKLocalSearchCompleter()

    /// The region suggestions are biased towards, normally where the user is.
    var region: MKCoordinateRegion {
        get { completer.region }
        set { completer.region = newValue }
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

    /// Turn a suggestion into a real `Place`.
    func resolve(_ suggestion: Suggestion) async throws -> Place {
        let request = MKLocalSearch.Request(completion: suggestion.completion)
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
    }

    private func applyQuery() {
        if query.isEmpty {
            suggestions = []
            completer.queryFragment = ""
        } else {
            completer.queryFragment = query
        }
    }

    /// Reads the completer's current results. Always called on the main actor.
    private func refreshSuggestions() {
        suggestions = completer.results.map { completion in
            Suggestion(title: completion.title, subtitle: completion.subtitle, completion: completion)
        }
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
            self.refreshSuggestions()
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        Task { @MainActor in
            self.suggestions = []
        }
    }
}
