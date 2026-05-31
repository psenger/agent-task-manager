import XCTest

final class AgentTaskManagerUITests: XCTestCase {
    var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launch()
    }

    func testWindowLaunches() {
        XCTAssertTrue(app.windows.firstMatch.exists)
    }
}
