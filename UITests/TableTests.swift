import XCTest

final class TableTests: XCTestCase {
    private func launchTable(hand: [Int]) throws -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeRight
        let app = XCUIApplication()
        let rivers = [[15, 23, 19, 28, 30], [31, 7, 3, 10, 25], [33, 13, 6, 9, 1], [29, 3, 14, 23, 17]]
        var wall = Array(repeating: Array(0..<34), count: 4).flatMap { $0 }
        for tile in hand + rivers.flatMap({ $0 }) { wall.remove(at: wall.firstIndex(of: tile)!) }
        var players = [[String: Any]]()
        for seat in 0..<4 {
            let cards = seat == 0 ? hand : Array(wall.prefix(13))
            if seat != 0 { wall.removeFirst(13) }
            let river = rivers[seat].map { ["tile": $0, "taken": false] as [String: Any] }
            players.append(["score": [136500, 126300, 58300, 78900][seat], "hand": cards,
                "melds": [], "flowers": [34 + seat], "river": river])
        }
        let game: [String: Any] = [
            "players": players, "wall": wall + Array(38..<42), "round": 1, "dealer": 0, "turn": 0,
            "phase": "discard", "hasDrawn": true, "choices": [],
        ]
        // Override the saved game in the launch argument domain, without test hooks in the app.
        let data = try JSONSerialization.data(withJSONObject: game)
        app.launchArguments = ["-local.table.v1", "<" + data.map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        XCTAssertTrue(app.buttons["tile.13"].waitForExistence(timeout: 8))
        return app
    }

    func testSingleReleaseAndCancel() throws {
        let app = try launchTable(hand: [0, 1, 3, 5, 7, 9, 11, 13, 15, 19, 21, 23, 25, 29])
        let first = app.buttons["tile.0"]
        let point = first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        point.press(forDuration: 0.3, thenDragTo: point.withOffset(CGVector(dx: 185, dy: 0)))
        XCTAssertTrue(app.buttons["tile.13"].exists)
        first.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        XCTAssertFalse(app.buttons["tile.13"].exists)
    }

    func testCompareAndConfirmWaits() throws {
        let app = try launchTable(hand: [0, 1, 2, 4, 5, 9, 10, 11, 18, 19, 20, 27, 27, 7])
        let last = app.buttons["tile.13"]
        let preview = app.images["wait.preview"]
        last.tap()
        XCTAssertTrue(last.isSelected)
        XCTAssertEqual(preview.label, "听四万剩2张、七万剩3张")
        let snapshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        snapshot.name = "Wait preview"
        snapshot.lifetime = .keepAlways
        add(snapshot)
        app.buttons["tile.3"].tap()
        XCTAssertEqual(preview.label, "听七万剩3张")
        XCTAssertEqual(app.buttons["wait.confirm"].label, "打出五万")
        app.buttons["wait.cancel"].tap()
        XCTAssertFalse(preview.exists)
        last.swipeUp()
        XCTAssertTrue(last.isSelected)
        app.buttons["wait.confirm"].tap()
        XCTAssertFalse(last.exists)
        XCTAssertTrue(app.images["wait.strip"].exists)
    }

    func testThirteenWaitsAndPause() throws {
        let app = try launchTable(hand: [0, 8, 9, 17, 18, 26, 27, 28, 29, 30, 31, 32, 33, 1])
        let last = app.buttons["tile.13"]
        last.tap()
        let preview = app.images["wait.preview"]
        XCTAssertEqual(preview.label.components(separatedBy: "、").count, 13)
        XCTAssertTrue(app.frame.contains(preview.frame))
        XCTAssertTrue(app.buttons["wait.confirm"].isHittable)
        app.buttons["pause"].tap()
        app.buttons["继续对局"].tap()
        XCTAssertFalse(preview.exists)
        XCTAssertTrue(last.exists)
        XCTAssertFalse(last.isSelected)
    }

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
        if buttons["wait.confirm"].exists { buttons["wait.confirm"].tap() }
        XCTAssertFalse(buttons["tile.13"].exists)
        pause.tap()
        buttons["继续对局"].tap()
        for _ in 0..<6 {
            if buttons["下一局"].exists { break }
            if buttons["过"].exists {
                buttons["过"].tap()
            } else if buttons["tile.13"].waitForExistence(timeout: 1) {
                buttons["tile.13"].swipeUp()
                if buttons["wait.confirm"].exists { buttons["wait.confirm"].tap() }
                XCTAssertFalse(buttons["tile.13"].exists)
                return
            }
        }
        XCTAssertTrue(buttons["下一局"].exists)
    }
}
