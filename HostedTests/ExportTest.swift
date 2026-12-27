import CoreTransferable
import SwiftData
import UniformTypeIdentifiers
import XCTest
@testable import MileageTracker

final class ExportTest: XCTestCase {
    @MainActor func testExports() async throws {
        let stops = try Tracker.shared.container.mainContext.fetch(FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date)]))
        for s in stops { print("SIM stop \(s.date) \(s.latitude),\(s.longitude) \(s.legRaw) \(Int(s.meters))m straight=\(Int(s.location.distance(from: .init(latitude: s.fromLatitude, longitude: s.fromLongitude))))m path=\(s.path.count / 2)pts") }
        XCTAssertGreaterThanOrEqual(stops.count, 2)
        XCTAssertTrue(stops.contains { $0.leg == .road })
        await Router.fillAddresses(for: stops)
        let log = DayLog(day: .now, entries: stops.indices.map { stops[$0].entry(before: $0 + 1 < stops.count ? stops[$0 + 1] : nil) })
        for s in log.stops { print("SIM place: \(s.times) @ \(s.address)") }
        // Goes through the same system path as the share sheet.
        try await export(CSVExport(log: log), .commaSeparatedText, "export.csv")
        try await export(PDFExport(log: log), .pdf, "export.pdf")
    }

    @MainActor func export<T: Transferable>(_ item: T, _ type: UTType, _ name: String) async throws {
        let provider = NSItemProvider()
        provider.register(item)
        let done = expectation(description: name)
        _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, error in
            print("SIM export \(name): \(url?.lastPathComponent ?? "nil") \(String(describing: error))")
            if name.hasSuffix("csv"), let url, let text = try? String(contentsOf: url, encoding: .utf8) { print(text.split(whereSeparator: \.isNewline).map { "SIM csv " + $0 }.joined(separator: "\n")) }
            if let url, let data = try? Data(contentsOf: url) {
                try? data.write(to: URL(filePath: "/tmp/out/\(name)"))
            }
            XCTAssertNotNil(url)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 60)
    }
}
