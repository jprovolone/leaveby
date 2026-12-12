import XCTest
@testable import LeaveBy

final class SmokeTests: XCTestCase {
    func testPlaceCoordinate() {
        let p = Place(name: "A", address: "1 Main St", latitude: 36.1, longitude: -86.7)
        XCTAssertEqual(p.coordinate.latitude, 36.1, accuracy: 0.0001)
    }
}
