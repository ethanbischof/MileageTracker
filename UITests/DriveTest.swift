import XCTest

final class DriveTest: XCTestCase {
    let app = XCUIApplication()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    @MainActor func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/out/\(name).png"))
    }
    @MainActor func allow(_ name: String, wait: Double) {
        let b = springboard.buttons[name]
        if b.waitForExistence(timeout: wait) { b.tap(); print("SIM tapped \(name)") }
    }
    @MainActor func texts(_ a: XCUIApplication) -> String {
        a.debugDescription.components(separatedBy: "\n").filter { $0.contains("StaticText") || $0.contains("Switch") }
            .compactMap { $0.components(separatedBy: "label: ").last }.joined(separator: " | ")
    }
    @MainActor func setSwitch() { app.switches.firstMatch.switches.firstMatch.tap() }

    @MainActor func testDrive() throws {
        continueAfterFailure = true
        app.launch(); sleep(2); shot("1-off")
        setSwitch(); allow("Allow While Using App", wait: 15)
        sleep(5); shot("2-on"); print("SIM on: \(texts(app))")
        XCUIDevice.shared.press(.home)
        for _ in 0..<49 { allow("Change to Always Allow", wait: 1); sleep(9) }
        print("SIM state \(app.state.rawValue)")
        app.activate(); allow("Change to Always Allow", wait: 2)
        sleep(20); print("SIM after drive: \(texts(app))"); shot("3-today")
        setSwitch(); sleep(15); print("SIM off: \(texts(app))")
        app.swipeUp(); sleep(1); shot("4-today-scrolled")
        app.tabBars.buttons["History"].tap(); sleep(2); shot("5-history")
        app.cells.element(boundBy: 0).tap(); sleep(3); shot("6-month")
        app.navigationBars.buttons.firstMatch.tap(); sleep(2)
        app.cells.element(boundBy: 1).tap(); sleep(3); shot("7-day")
        app.tabBars.buttons["Export"].tap(); sleep(3); shot("8-export-day"); print("SIM export day: \(texts(app))")
        app.buttons["Month"].firstMatch.tap(); sleep(3); shot("9-export-month"); print("SIM export month: \(texts(app))")
        app.buttons["PDF with Map"].tap(); sleep(8); shot("10-share")
    }

    @MainActor func distance() -> String {
        app.debugDescription.components(separatedBy: "'").first { $0.hasSuffix(" mi") } ?? "?"
    }

    /// Drives without stopping, but pauses in the middle, as for a lunch detour.
    @MainActor func testDetour() throws {
        continueAfterFailure = true
        app.launch(); setSwitch(); allow("Allow While Using App", wait: 15)
        sleep(200); app.buttons["Pause Tracking"].tap(); sleep(5)
        let before = distance(); shot("d1-paused")
        XCUIDevice.shared.press(.home); sleep(200); app.activate(); sleep(25)
        print("SIM detour: \(before) when paused, \(distance()) after 200 s of paused driving")
        app.terminate(); app.launch(); sleep(3)
        app.buttons["Resume Tracking"].tap(); sleep(12)
        print("SIM detour: \(distance()) just after resuming")
        XCUIDevice.shared.press(.home); sleep(200); app.activate()
        setSwitch(); sleep(30); let full = distance(); print("SIM detour: \(full) at the end | \(texts(app))"); shot("d2-end")

        app.swipeUp(); sleep(1); app.buttons["Trim Route"].tap(); sleep(4); shot("d3-trim"); print("SIM trim sheet: \(texts(app))")
        let start = app.cells.containing(NSPredicate(format: "label BEGINSWITH 'Start'")).firstMatch
        if start.exists { start.tap() } else { app.staticTexts["Start"].firstMatch.tap() }
        sleep(2); shot("d4-trim-start")
        app.cells.element(boundBy: 1).tap(); sleep(2); shot("d5-trim-picked")
        app.buttons["Done"].tap(); sleep(3); app.swipeDown(); sleep(1); print("SIM trimmed: \(distance()), was \(full)"); shot("d6-trimmed")
        app.swipeUp(); sleep(1); app.buttons["Trim Route"].tap(); sleep(3); app.swipeUp(); sleep(1); shot("d7-restore")
        app.buttons["Restore Full Route"].tap(); sleep(1); app.buttons["Done"].tap(); sleep(2); app.swipeDown(); sleep(1)
        print("SIM restored: \(distance())")
    }

    @MainActor func testWidget() throws {
        continueAfterFailure = true
        app.launch(); setSwitch(); allow("Allow While Using App", wait: 15); sleep(3)
        setSwitch(); sleep(2)
        XCUIDevice.shared.press(.home); sleep(2)
        let icon = springboard.icons["Mileage"]
        icon.press(forDuration: 1.5); sleep(2); shot("w1-menu")
        print("SIM menu: \(springboard.buttons.allElementsBoundByIndex.map { "\($0.label)#\($0.identifier)" })")
        let small = springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'small' OR identifier CONTAINS[c] 'small'")).firstMatch
        if small.exists { small.tap() }
        sleep(5); shot("w2-widget")
        app.terminate(); sleep(2); print("SIM app state before Start: \(app.state.rawValue)")
        for (name, next) in [("Start", "Pause"), ("Pause", "Resume"), ("Resume", "Pause"), ("Stop", "Start")] {
            let b = springboard.buttons[name]
            XCTAssertTrue(b.waitForExistence(timeout: 10), name)
            if b.exists { b.tap() }
            XCTAssertTrue(springboard.buttons[next].waitForExistence(timeout: 15), "\(name) -> \(next)")
            sleep(25); shot("w3-after-\(name)"); print("SIM widget \(name): app state \(app.state.rawValue)")
        }
        app.launch(); sleep(5); print("SIM app after widget: \(texts(app))"); shot("w7-app")
    }
}
