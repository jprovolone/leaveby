import XCTest
@testable import LeaveBy

@MainActor
final class SavedRoutesTests: XCTestCase {

    private func place(_ name: String, _ lat: Double) -> Place {
        Place(name: name, address: "", latitude: lat, longitude: -86.0)
    }

    private func trip(start: Place? = nil) -> Trip {
        let a = start ?? place("Home", 36.0)
        let stop = Stop(place: place("Kroger", 36.1), minutes: 15)
        let b = place("Work", 36.2)
        return Trip(
            start: a, stops: [stop], destination: b, mode: .arriveBy, time: Date(),
            routeChoices: [Trip.legKey(from: a, to: stop.place): "I-65 N"]
        )
    }

    private func freshDefaults() -> UserDefaults {
        let name = "SavedRoutesTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testSavedRouteKeepsStopsAndPickedRoutesAcrossRelaunch() {
        let defaults = freshDefaults()
        let store = SavedRouteStore(defaults: defaults)
        store.save(SavedRouteRules.makeRoute(name: "Morning", trip: trip()))

        let again = SavedRouteStore(defaults: defaults)
        XCTAssertEqual(again.routes.count, 1)
        XCTAssertEqual(again.routes[0].stops.first?.minutes, 15)
        XCTAssertEqual(again.routes[0].routeChoices.values.first, "I-65 N")
    }

    func testRouteChoicesStillMatchTheLegsAfterLoading() {
        let store = SavedRouteStore(defaults: freshDefaults())
        let original = trip()
        store.save(SavedRouteRules.makeRoute(name: "Morning", trip: original))
        let saved = store.routes[0]
        let key = Trip.legKey(from: saved.start, to: saved.stops[0].place)
        XCTAssertEqual(saved.routeChoices[key], "I-65 N")
    }

    func testSavingUnderTheSameNameReplaces() {
        let store = SavedRouteStore(defaults: freshDefaults())
        store.save(SavedRouteRules.makeRoute(name: "Morning", trip: trip()))
        store.save(SavedRouteRules.makeRoute(name: "morning", trip: trip()))
        XCTAssertEqual(store.routes.count, 1)
    }

    func testNewestFirstAndDelete() {
        let store = SavedRouteStore(defaults: freshDefaults())
        store.save(SavedRouteRules.makeRoute(name: "One", trip: trip()))
        store.save(SavedRouteRules.makeRoute(name: "Two", trip: trip()))
        XCTAssertEqual(store.routes.map(\.name), ["Two", "One"])
        store.delete(store.routes[0].id)
        XCTAssertEqual(store.routes.map(\.name), ["One"])
    }

    func testCurrentLocationStartIsFlaggedAndNamedSensibly() {
        let here = place(SavedRouteRules.currentLocationName, 36.0)
        let route = SavedRouteRules.makeRoute(name: "To Work", trip: trip(start: here))
        XCTAssertTrue(route.startIsCurrentLocation)
        XCTAssertEqual(SavedRouteRules.suggestedName(start: here, destination: place("Work", 36.2)), "To Work")
        XCTAssertEqual(SavedRouteRules.suggestedName(start: place("Home", 36.0), destination: place("Work", 36.2)), "Home to Work")
    }

    func testSummaryCountsStops() {
        let route = SavedRouteRules.makeRoute(name: "x", trip: trip())
        XCTAssertEqual(route.summary, "Home to Work · 1 stop")
    }

    func testViewModelAppliesRouteButKeepsTheTime() {
        let model = TripViewModel(provider: DemoTravelTimeProvider())
        let before = model.time
        model.apply(SavedRouteRules.makeRoute(name: "Morning", trip: trip()))
        XCTAssertEqual(model.destination?.name, "Work")
        XCTAssertEqual(model.stops.count, 1)
        XCTAssertEqual(model.time, before)
    }
}
