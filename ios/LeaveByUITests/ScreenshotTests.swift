import XCTest

/// Screenshot harness: captures the main screens as attachments so CI can export
/// them from the .xcresult (xcrun xcresulttool export attachments).
/// Nothing here asserts on the UI, it only takes pictures of whatever is on screen.
final class ScreenshotTests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    /// Attach a screenshot of the app under test, kept in the result bundle.
    private func snap(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCaptureMainScreens() {
        continueAfterFailure = true

        let app = XCUIApplication()
        app.launchArguments += ["-demo", "-expanded"]
        app.launch()

        // Give the map a moment to render before the first shot.
        Thread.sleep(forTimeInterval: 3)

        snap(app, "01-launch")

        // The sheet opens at the medium size with -expanded. Visit each tab.
        snap(app, "02-trip-tab")

        let stopsTab = app.buttons["tab-stops"]
        if stopsTab.exists {
            stopsTab.tap()
            Thread.sleep(forTimeInterval: 1)
            snap(app, "03-stops-tab")
        }

        let timelineTab = app.buttons["tab-timeline"]
        if timelineTab.exists {
            timelineTab.tap()
            Thread.sleep(forTimeInterval: 1)
            snap(app, "04-timeline-tab")
        }

        snap(app, "05-final")

        // A second launch with the sheet fully up, to see the When section on the Trip tab.
        app.terminate()
        let tall = XCUIApplication()
        tall.launchArguments += ["-demo", "-large"]
        tall.launch()
        Thread.sleep(forTimeInterval: 3)
        snap(tall, "06-trip-large")

        tall.swipeUp()
        Thread.sleep(forTimeInterval: 1)
        snap(tall, "07-trip-large-scrolled")
    }
}
