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
        sleep(20); print("SIM after drive: \(texts(app))"); shot("3-after-drive")
        app.swipeUp(); sleep(1); shot("4-scrolled"); app.swipeDown()
        app.buttons["Pause Tracking"].tap(); sleep(3); shot("5-paused"); print("SIM paused: \(texts(app))")
        app.terminate(); app.launch(); sleep(3)
        XCTAssertTrue(app.buttons["Resume Tracking"].exists, "still paused after relaunch")
        app.buttons["Resume Tracking"].tap(); sleep(8)
        XCTAssertTrue(app.buttons["Pause Tracking"].exists)
        setSwitch(); sleep(15); print("SIM off: \(texts(app))"); shot("6-off")
        app.tabBars.buttons["History"].tap(); sleep(2); shot("7-history"); print("SIM history: \(texts(app))")
        app.cells.firstMatch.tap(); sleep(3); shot("8-day")
        XCUIDevice.shared.appearance = .dark; sleep(2); shot("9-day-dark"); XCUIDevice.shared.appearance = .light
        app.swipeUp(); app.buttons["PDF with Map"].tap(); sleep(6); shot("10-share")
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
        let start = springboard.buttons["Start"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        if start.exists { start.tap() }
        sleep(12); shot("w3-started"); print("SIM app state after Start: \(app.state.rawValue)")
        XCUIDevice.shared.appearance = .dark; sleep(3); shot("w4-dark"); XCUIDevice.shared.appearance = .light
        sleep(200); shot("w5-later")
        let stop = springboard.buttons["Stop"]; XCTAssertTrue(stop.exists)
        if stop.exists { stop.tap() }
        sleep(8); shot("w6-stopped")
        app.launch(); sleep(5); print("SIM app after widget: \(texts(app))"); shot("w7-app")
    }
}
