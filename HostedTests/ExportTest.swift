import XCTest
@testable import MileageTracker
final class ExportTest: XCTestCase {
    @MainActor func testExports() async throws {
        for line in try String(contentsOf: DiagnosticLog.export(), encoding: .utf8).split(separator: "\n") { print("SIM log \(line)") }
    }
}
