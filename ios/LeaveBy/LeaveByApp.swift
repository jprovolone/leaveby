import Foundation
import SwiftUI

/// LeaveBy works backwards from an arrival time, so it always knows when to leave.
@main
struct LeaveByApp: App {

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

extension LeaveByApp {

    /// True when the app was launched with the `-demo` argument, which swaps in the
    /// fake drive times and a sample trip. Used for screenshots and UI tests.
    static var isDemoMode: Bool {
        ProcessInfo.processInfo.arguments.contains("-demo")
    }

    /// The view model for this launch: the deterministic demo provider with a sample
    /// trip already loaded, or MapKit for the real drive times.
    @MainActor
    static func makeViewModel() -> TripViewModel {
        if isDemoMode {
            return TripViewModel(
                provider: DemoTravelTimeProvider(),
                trip: DemoTravelTimeProvider.demoTrip()
            )
        }
        return TripViewModel(provider: MapKitTravelTimeProvider())
    }
}
