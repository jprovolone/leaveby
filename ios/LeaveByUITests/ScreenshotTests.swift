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
        app.launchArguments += ["-demo"]
        app.launch()

        // Give the map a moment to render before the first shot.
        Thread.sleep(forTimeInterval: 3)

        snap(app, "01-launch")

        let addStopButton = app.buttons["addStopButton"]
        if addStopButton.exists {
            addStopButton.tap()
            Thread.sleep(forTimeInterval: 1)
            snap(app, "02-add-stop")
        }

        let hero = app.staticTexts["leaveAtLabel"]
        if hero.exists {
            hero.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            snap(app, "03-expanded")
            app.swipeUp()
            Thread.sleep(forTimeInterval: 1)
        }

        snap(app, "04-final")
    }
}
