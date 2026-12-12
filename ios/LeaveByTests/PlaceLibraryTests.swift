import XCTest
@testable import LeaveBy

@MainActor
final class PlaceLibraryTests: XCTestCase {

    private func place(_ name: String, _ lat: Double = 36.0, _ lon: Double = -86.0) -> Place {
        Place(name: name, address: "", latitude: lat, longitude: lon)
    }

    private func freshDefaults() -> UserDefaults {
        let name = "PlaceLibraryTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    func testNewestRecentGoesFirstAndSamePlaceIsNotRepeated() {
        var list: [Place] = []
        list = PlaceListRules.inserting(place("A", 36.1, -86.1), into: list)
        list = PlaceListRules.inserting(place("B", 36.2, -86.2), into: list)
        list = PlaceListRules.inserting(place("A again", 36.1, -86.1), into: list)
        XCTAssertEqual(list.map(\.name), ["A again", "B"])
    }

    func testRecentsAreCapped() {
        var list: [Place] = []
        for i in 0..<20 { list = PlaceListRules.inserting(place("P\(i)", 36 + Double(i) / 100, -86), into: list) }
        XCTAssertEqual(list.count, PlaceListRules.recentLimit)
        XCTAssertEqual(list.first?.name, "P19")
    }

    func testCurrentLocationIsNotRemembered() {
        XCTAssertFalse(PlaceListRules.isRememberable(place("Current Location")))
        XCTAssertTrue(PlaceListRules.isRememberable(place("YMCA")))
    }

    func testFavoritesAndRecentsSurviveRelaunch() {
        let defaults = freshDefaults()
        let first = PlaceLibrary(defaults: defaults)
        first.addFavorite(place("Gym", 35.9, -86.8))
        first.recordRecent(place("Kroger", 35.8, -86.7))

        let second = PlaceLibrary(defaults: defaults)
        XCTAssertEqual(second.favorites.map(\.place.name), ["Gym"])
        XCTAssertEqual(second.recents.map(\.name), ["Kroger"])
    }

    func testSavingTheSamePlaceTwiceKeepsOne() {
        let library = PlaceLibrary(defaults: freshDefaults())
        library.addFavorite(place("Gym", 35.9, -86.8))
        library.addFavorite(place("Gym again", 35.9, -86.8))
        XCTAssertEqual(library.favorites.count, 1)
        XCTAssertTrue(library.isSaved(place("x", 35.9, -86.8)))
    }

    func testRemoveFavorite() {
        let library = PlaceLibrary(defaults: freshDefaults())
        library.addFavorite(place("Gym", 35.9, -86.8))
        library.removeFavorite(library.favorites[0].id)
        XCTAssertTrue(library.favorites.isEmpty)
    }

    func testHomeAndWorkAreSavedNamedAndListedFirst() {
        let defaults = freshDefaults()
        let library = PlaceLibrary(defaults: defaults)
        library.addFavorite(place("Gym", 35.9, -86.8))
        library.set(.work, to: place("Kraft Dr office", 36.1, -86.7))
        library.set(.home, to: place("4020 Chartwell Ct", 35.7, -86.9))

        XCTAssertEqual(library.places.map(\.title), ["Home", "Work", "Gym"])
        XCTAssertEqual(PlaceLibrary(defaults: defaults).home?.latitude, 35.7)
    }

    func testClearingHomeRemovesIt() {
        let library = PlaceLibrary(defaults: freshDefaults())
        library.set(.home, to: place("House", 35.7, -86.9))
        library.set(.home, to: nil)
        XCTAssertNil(library.home)
        XCTAssertTrue(library.places.isEmpty)
    }
}
