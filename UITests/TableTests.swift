import XCTest

final class TableTests: XCTestCase {
    func testPlayAndResume() {
        continueAfterFailure = false
        let app = XCUIApplication()
        XCUIDevice.shared.orientation = .landscapeRight
        app.launch()
        let buttons = app.buttons
        let pause = buttons["pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
        if buttons["下一局"].exists { buttons["下一局"].tap() }
        pause.tap()
        buttons["重新发牌"].tap()
        buttons["重新发牌"].firstMatch.tap()
        let first = buttons["tile.0"]
        XCTAssertTrue(buttons["tile.13"].waitForExistence(timeout: 3))
        let before = (0..<14).map { buttons["tile.\($0)"].label }
        let sound = buttons["sound"]
        sound.tap()
        app.terminate()
        app.launch()
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertEqual(before, (0..<14).map { buttons["tile.\($0)"].label })
        sound.tap()
        first.tap()
        XCTAssertTrue(first.isSelected)
        first.tap()
        XCTAssertFalse(buttons["tile.13"].exists)
        pause.tap()
        buttons["继续对局"].tap()
        for _ in 0..<6 {
            if buttons["下一局"].exists { break }
            if buttons["过"].exists {
                buttons["过"].tap()
            } else if buttons["tile.13"].waitForExistence(timeout: 1) {
                buttons["tile.13"].swipeUp()
                XCTAssertFalse(buttons["tile.13"].exists)
                return
            }
        }
        XCTAssertTrue(buttons["下一局"].exists)
    }
}
