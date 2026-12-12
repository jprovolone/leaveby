import XCTest

final class LaunchTests: XCTestCase {
    func testLaunchShowsApp() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["LeaveBy"].waitForExistence(timeout: 10))
    }
}
