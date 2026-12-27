import XCTest

final class DriveTest: XCTestCase {
    let app = XCUIApplication()
    let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    @MainActor func shot(_ name: String) {
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(filePath: "/tmp/out/\(name).png"))
    }

    @MainActor func answer(_ button: String, wait: Double) -> Bool {
        let b = springboard.buttons[button]
        guard b.waitForExistence(timeout: wait) else { print("SIM no prompt: \(button)"); return false }
        shot("prompt-\(button.replacingOccurrences(of: " ", with: "-"))")
        b.tap(); print("SIM tapped: \(button)")
        return true
    }

    @MainActor func texts() -> [String] { [app.debugDescription.components(separatedBy: "\n").filter { $0.contains("StaticText") }.compactMap { $0.components(separatedBy: "label: ").last }.joined(separator: " | ")] }

    @MainActor func testDrive() throws {
        continueAfterFailure = true
        app.launch()
        XCTAssertTrue(app.buttons["Turn On"].waitForExistence(timeout: 20))
        shot("1-off")
        app.buttons["Turn On"].tap()
        _ = answer("Allow While Using App", wait: 8)
        XCTAssertTrue(app.buttons["Turn Off"].waitForExistence(timeout: 5))
        _ = answer("Change to Always Allow", wait: 5)
        sleep(5); shot("2-on")

        XCUIDevice.shared.press(.home)
        _ = answer("Change to Always Allow", wait: 20)
        shot("3-background")
        sleep(170)
        print("SIM state before reopening: \(app.state.rawValue) (3 = running in background)")
        XCTAssertEqual(app.state, .runningBackground)

        app.activate()
        _ = answer("Change to Always Allow", wait: 3)
        let pending = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Finding road'"))
        for _ in 0..<30 where pending.count > 0 { sleep(3) }
        XCTAssertEqual(pending.count, 0, "routes finished")
        print("SIM after drive: \(texts())"); shot("4-after-drive")

        sleep(15); app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["Turn Off"].waitForExistence(timeout: 20), "still on after relaunch")
        sleep(3); print("SIM after relaunch: \(texts())")
        app.buttons["Turn Off"].tap()
        XCTAssertTrue(app.buttons["Turn On"].waitForExistence(timeout: 5))
        sleep(10); print("SIM after off: \(texts())"); shot("5-off-after")
        for kind in ["PDF", "CSV"] {
            app.buttons[kind].tap(); sleep(8); shot("6-share-\(kind)")
            print("SIM share \(kind): \(app.state.rawValue)")
            app.terminate(); app.launch(); sleep(3)
        }
    }
}
