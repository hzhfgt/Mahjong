import XCTest

final class TableTests: XCTestCase {
    private func launchTable(hand: [Int], wildcard: Int? = nil, responding: Bool = false) throws -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeRight
        let app = XCUIApplication()
        let rivers = [[15, 23, 19, 28, 30], [31, 7, 3, 10, 25], [33, 13, 6, 9, 1], [29, 3, 14, 23, 17]]
        var wall = Array(repeating: Array(0..<34), count: 4).flatMap { $0 }
        if let wildcard { wall.remove(at: wall.firstIndex(of: wildcard)!) }
        for tile in hand + rivers.flatMap({ $0 }) { wall.remove(at: wall.firstIndex(of: tile)!) }
        var players = [[String: Any]]()
        for seat in 0..<4 {
            let cards = seat == 0 ? hand : Array(wall.prefix(13))
            if seat != 0 { wall.removeFirst(13) }
            let river = rivers[seat].map { ["tile": $0, "taken": false] as [String: Any] }
            players.append(["score": [136500, 126300, 58300, 78900][seat], "hand": cards,
                "melds": [], "flowers": [34 + seat], "river": river])
        }
        var game: [String: Any] = [
            "players": players, "wall": wall + Array(38..<42), "round": 1, "dealer": 0,
            "turn": responding ? 3 : 0, "phase": responding ? "response" : "discard",
            "hasDrawn": !responding, "choices": [],
        ]
        game["wildcard"] = wildcard
        // Override the saved game in the launch argument domain, without test hooks in the app.
        let data = try JSONSerialization.data(withJSONObject: game)
        app.launchArguments = ["-local.table.v1", "<" + data.map { String(format: "%02x", $0) }.joined() + ">"]
        app.launch()
        app.buttons["继续上局"].tap()
        XCTAssertTrue(app.buttons["tile.\(hand.count - 1)"].waitForExistence(timeout: 8))
        return app
    }

    func testStartAndSwitchModes() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeRight
        let app = XCUIApplication()
        app.launch()
        let buttons = app.buttons
        let wild = buttons["平定癞子模式"]
        XCTAssertTrue(wild.waitForExistence(timeout: 8))
        XCTAssertFalse(buttons["pause"].exists)
        wild.tap()
        buttons["高手"].tap()
        XCTAssertTrue(buttons["高手"].isSelected)
        XCTAssertTrue(wild.isSelected)
        XCTAssertFalse(buttons["标准规则"].isSelected)
        let menu = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        menu.name = "Mode selection"
        menu.lifetime = .keepAlways
        add(menu)
        buttons["开始游戏"].tap()
        let indicator = app.images["wildcard"]
        XCTAssertTrue(indicator.waitForExistence(timeout: 3))
        let before = indicator.label
        let hand = (0..<14).map { buttons["tile.\($0)"].label }
        app.terminate()
        app.launch()
        XCTAssertTrue(wild.isSelected)
        XCTAssertTrue(buttons["高手"].isSelected)
        buttons["继续上局"].tap()
        XCTAssertEqual(indicator.label, before)
        XCTAssertEqual((0..<14).map { buttons["tile.\($0)"].label }, hand)
        buttons["pause"].tap()
        XCTAssertTrue(buttons["高手"].isSelected)
        buttons["初级"].tap()
        XCTAssertTrue(buttons["初级"].isSelected)
        let pause = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        pause.name = "Next difficulty"
        pause.lifetime = .keepAlways
        add(pause)
        buttons["返回首页"].tap()
        XCTAssertEqual(buttons["继续上局"].value as? String, "平定癞子模式 · 高手")
        XCTAssertTrue(buttons["初级"].isSelected)
        buttons["继续上局"].tap()
        buttons["pause"].tap()
        buttons["重新发牌"].tap()
        buttons["重新发牌"].firstMatch.tap()
        XCTAssertTrue(indicator.exists)
        buttons["pause"].tap()
        buttons["返回首页"].tap()
        XCTAssertEqual(buttons["继续上局"].value as? String, "平定癞子模式 · 初级")
        buttons["标准规则"].tap()
        buttons["开始游戏"].tap()
        XCTAssertTrue(buttons["tile.13"].exists)
        XCTAssertFalse(indicator.exists)
    }

    func testPingdingCanWinButNotChowOnUpstreamDiscard() throws {
        // Seat 3 discarded 17. One matching tile and two wildcards cannot claim a pong or kong.
        let app = try launchTable(hand: [0, 1, 2, 9, 10, 11, 15, 16, 17, 18, 19, 32, 32],
            wildcard: 32, responding: true)
        XCTAssertFalse(app.buttons["吃"].exists)
        XCTAssertFalse(app.buttons["碰"].exists)
        XCTAssertFalse(app.buttons["杠"].exists)
        app.buttons["胡"].tap()
        XCTAssertTrue(app.buttons["下一局"].waitForExistence(timeout: 3))
    }

    func testWildcardWaitsFitTable() throws {
        let app = try launchTable(hand: [0, 1, 2, 9, 10, 11, 18, 19, 20, 27, 27, 27, 32, 7], wildcard: 32)
        XCTAssertEqual(app.images["wildcard"].label, "本局癞子：发")
        XCTAssertEqual(app.buttons["tile.12"].label, "发，癞子")
        app.buttons["tile.13"].tap()
        let preview = app.images["wait.preview"]
        XCTAssertEqual(preview.label.components(separatedBy: "、").count, 34)
        XCTAssertTrue(preview.label.contains("发剩2张"))
        XCTAssertTrue(app.frame.contains(preview.frame))
        let snapshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        snapshot.name = "Wildcard waits"
        snapshot.lifetime = .keepAlways
        add(snapshot)
        app.buttons["wait.confirm"].tap()
        XCTAssertTrue(app.frame.contains(app.images["wait.strip"].frame))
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
        buttons["标准规则"].tap()
        buttons["开始游戏"].tap()
        XCTAssertTrue(pause.waitForExistence(timeout: 8))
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
        buttons["继续上局"].tap()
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
