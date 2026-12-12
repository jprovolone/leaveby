import XCTest
@testable import LeaveBy

final class MapsAndReminderTests: XCTestCase {

    private func place(_ name: String, _ lat: Double, _ lon: Double) -> Place {
        Place(name: name, address: "", latitude: lat, longitude: lon)
    }

    func testGoogleURLHasOriginDestinationAndStopsInOrder() throws {
        let trip = Trip(
            start: place("Home", 35.7, -86.9),
            stops: [
                Stop(place: place("Kroger", 35.9, -86.8), minutes: 15),
                Stop(place: place("Bank", 36.0, -86.7), minutes: 5)
            ],
            destination: place("Office", 36.1, -86.78),
            mode: .arriveBy,
            time: Date()
        )
        let url = try XCTUnwrap(MapsLauncher.googleURL(for: trip))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }

        XCTAssertEqual(url.host, "www.google.com")
        XCTAssertEqual(value("origin"), "35.7,-86.9")
        XCTAssertEqual(value("destination"), "36.1,-86.78")
        XCTAssertEqual(value("waypoints"), "35.9,-86.8|36.0,-86.7")
        XCTAssertEqual(value("travelmode"), "driving")
    }

    func testGoogleURLHasNoWaypointsWithoutStops() throws {
        let trip = Trip(start: place("A", 1, 2), destination: place("B", 3, 4), time: Date())
        let url = try XCTUnwrap(MapsLauncher.googleURL(for: trip))
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertNil(items.first { $0.name == "waypoints" })
    }

    func testReminderDueDateSubtractsMinutes() {
        let leave = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(ReminderMaker.dueDate(leaveAt: leave, minutesBefore: 0), leave)
        XCTAssertEqual(ReminderMaker.dueDate(leaveAt: leave, minutesBefore: 10), leave.addingTimeInterval(-600))
    }
}
