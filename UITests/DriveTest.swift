import XCTest
final class DriveTest: XCTestCase {
    let app = XCUIApplication(), springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    @MainActor func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/out/\(n).png")) }
    @MainActor func value() -> String { "\(app.switches.firstMatch.value ?? "nil")" }
    @MainActor func allow(_ n: String, _ w: Double) { let b = springboard.buttons[n]; if b.waitForExistence(timeout: w) { b.tap(); print("SIM tapped \(n)") } }
    @MainActor func testDeny() throws {
        app.launch(); app.switches.firstMatch.switches.firstMatch.tap()
        let b = springboard.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Don'")).firstMatch
        XCTAssertTrue(b.waitForExistence(timeout: 20)); shot("d1-prompt"); b.tap(); sleep(2)
        shot("d2-denied"); print("SIM after deny: \(value())"); XCTAssertEqual(value(), "0")
        app.switches.firstMatch.switches.firstMatch.tap()
        XCTAssertTrue(app.alerts["Location Access Is Off"].waitForExistence(timeout: 5)); shot("d3-alert")
        app.alerts.buttons["Cancel"].tap(); sleep(1); XCTAssertEqual(value(), "0")
        app.swipeUp(); sleep(1); shot("d4-bottom")
    }
    @MainActor func testLog() throws {
        app.launch(); app.switches.firstMatch.switches.firstMatch.tap(); allow("Allow While Using App", 20); sleep(8)
        XCTAssertEqual(value(), "1"); XCUIDevice.shared.press(.home); sleep(25); allow("Change to Always Allow", 3)
        app.activate(); sleep(1); allow("Change to Always Allow", 2); app.terminate(); app.launch(); sleep(4)
        shot("l1-today"); app.swipeUp(); sleep(1); app.buttons["Share Diagnostic Log"].firstMatch.tap(); sleep(5); shot("l2-share")
        XCUIDevice.shared.press(.home); sleep(2); springboard.swipeLeft(); sleep(1); shot("l3-home")
        app.activate(); app.tabBars.buttons["Export"].tap(); sleep(2); shot("l4-export")
    }
    @MainActor func testShare() throws {
        app.launch(); shot("s0-today"); app.tabBars.buttons["Export"].tap(); sleep(1); shot("s1-export")
        app.buttons["PDF with Map"].firstMatch.tap(); shot("s2-working")
        app.tabBars.buttons["History"].tap(); XCTAssertTrue(app.navigationBars["History"].waitForExistence(timeout: 3), "app responds while exporting"); shot("s3-responsive")
        app.tabBars.buttons["Export"].tap(); sleep(8); shot("s4-sheet"); print("SIM sheet: \(app.otherElements["ActivityListView"].exists) copy: \(app.cells["Copy"].exists)")
    }
    @MainActor func testMap() throws {
        app.launch(); app.tabBars.buttons["History"].tap(); sleep(1); shot("m0-history")
        app.cells.element(boundBy: 1).tap(); sleep(6); shot("m1-day")
        app.buttons["Route Map"].firstMatch.tap(); sleep(6); shot("m2-map"); app.buttons["Done"].firstMatch.tap(); sleep(1)
        app.swipeUp(); sleep(1); app.buttons["Trim Route"].firstMatch.tap(); sleep(4); shot("m3-trim")
        app.buttons["Cancel"].firstMatch.tap(); sleep(1); XCUIDevice.shared.press(.home); sleep(2); shot("m4-home")
    }
}
