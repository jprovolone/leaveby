import Combine
import CoreLocation
import Foundation

/// One-shot access to the user's current position, as a `Place`.
@MainActor
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {

    /// The last place we resolved, if any.
    @Published private(set) var current: Place? = nil

    /// The location permission state, mirrored so views can react to it.
    @Published private(set) var status: CLAuthorizationStatus = .notDetermined

    private let manager: CLLocationManager

    /// Waits for the single fix that `requestLocation()` produces.
    private var locationContinuation: CheckedContinuation<CLLocation?, Never>?

    /// Waits for the user to answer the permission prompt.
    private var authorizationContinuations: [CheckedContinuation<CLAuthorizationStatus, Never>] = []

    override init() {
        let manager = CLLocationManager()
        self.manager = manager
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        status = manager.authorizationStatus
    }

    /// Ask for permission when needed, take one fix, and turn it into a `Place`.
    /// Returns nil when permission is denied or no fix can be taken.
    func requestCurrentPlace() async -> Place? {
        let authorization = await resolveAuthorization()
        guard authorization == .authorizedWhenInUse || authorization == .authorizedAlways else {
            return nil
        }
        guard let location = await requestOneShotLocation() else {
            return nil
        }
        let resolved = await place(from: location)
        current = resolved
        return resolved
    }

    // MARK: - Permission

    private func resolveAuthorization() async -> CLAuthorizationStatus {
        let currentStatus = manager.authorizationStatus
        if currentStatus != .notDetermined {
            return currentStatus
        }
        manager.requestWhenInUseAuthorization()
        return await withCheckedContinuation { continuation in
            // The prompt may already have been answered by the time we get here.
            if manager.authorizationStatus != .notDetermined {
                continuation.resume(returning: manager.authorizationStatus)
            } else {
                authorizationContinuations.append(continuation)
            }
        }
    }

    private func handleAuthorizationChange() {
        let newStatus = manager.authorizationStatus
        status = newStatus
        guard newStatus != .notDetermined, !authorizationContinuations.isEmpty else { return }
        let waiters = authorizationContinuations
        authorizationContinuations = []
        for waiter in waiters {
            waiter.resume(returning: newStatus)
        }
    }

    // MARK: - One fix

    private func requestOneShotLocation() async -> CLLocation? {
        return await withCheckedContinuation { continuation in
            if locationContinuation != nil {
                // A fix is already on its way, so do not clobber the waiter.
                continuation.resume(returning: nil)
            } else {
                locationContinuation = continuation
                manager.requestLocation()
            }
        }
    }

    /// Resumes the waiting continuation exactly once, then forgets it.
    private func finishLocationRequest(with location: CLLocation?) {
        guard let continuation = locationContinuation else { return }
        locationContinuation = nil
        continuation.resume(returning: location)
    }

    // MARK: - Reverse geocoding

    private func place(from location: CLLocation) async -> Place? {
        let coordinate = location.coordinate
        let fallback = String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
        var address = fallback
        do {
            let placemarks = try await CLGeocoder().reverseGeocodeLocation(location)
            if let placemark = placemarks.first {
                address = Self.readableAddress(from: placemark, fallback: fallback)
            }
        } catch {
            // Keep the coordinates as the address; the fix itself is still useful.
        }
        return Place(
            name: "Current Location",
            address: address,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
    }

    private static func readableAddress(from placemark: CLPlacemark, fallback: String) -> String {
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
        if parts.isEmpty { return fallback }
        return parts.joined(separator: ", ")
    }

    // MARK: - CLLocationManagerDelegate

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in
            self.handleAuthorizationChange()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in
            self.finishLocationRequest(with: last)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.finishLocationRequest(with: nil)
        }
    }
}
