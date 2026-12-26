import XCTest

final class HostSmokeTests: XCTestCase {
    func testLaunchShowsTranslationAndRejectsEmptyInput() {
        let app = XCUIApplication()
        app.launch()

        let translate = app.buttons["translateButton"]
        XCTAssertTrue(translate.waitForExistence(timeout: 10))
        XCTAssertFalse(translate.isEnabled)

        let source = app.textViews["sourceText"]
        XCTAssertTrue(source.exists)
        source.tap()
        source.typeText("Hello")
        XCTAssertTrue(translate.isEnabled)
    }
}
