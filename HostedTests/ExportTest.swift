import CoreTransferable
import SwiftData
import UniformTypeIdentifiers
import XCTest
@testable import MileageTracker

final class ExportTest: XCTestCase {
    @MainActor func testExports() async throws {
        let stops = try Tracker.shared.container.mainContext.fetch(FetchDescriptor<Stop>(sortBy: [SortDescriptor(\.date)]))
        for s in stops { print("SIM stop \(s.date) \(s.latitude),\(s.longitude) \(s.legRaw) \(Int(s.meters))m straight=\(Int(s.location.distance(from: .init(latitude: s.fromLatitude, longitude: s.fromLongitude))))m path=\(s.path.count / 2)pts") }
        XCTAssertGreaterThanOrEqual(stops.count, 3)
        XCTAssertTrue(stops.contains { $0.leg == .road })
        let log = DayLog(day: .now, entries: stops.map {
            .init(date: $0.date, latitude: $0.latitude, longitude: $0.longitude, meters: $0.meters, method: $0.legRaw,
                  path: $0.path.isEmpty ? [$0.fromLatitude, $0.fromLongitude, $0.latitude, $0.longitude] : $0.path)
        })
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
            if let url, let data = try? Data(contentsOf: url) {
                try? data.write(to: URL(filePath: "/tmp/out/\(name)"))
            }
            XCTAssertNotNil(url)
            done.fulfill()
        }
        await fulfillment(of: [done], timeout: 60)
    }
}
