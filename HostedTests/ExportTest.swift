import CoreLocation
import CoreTransferable
import SwiftData
import UniformTypeIdentifiers
import XCTest
@testable import MileageTracker

final class ExportTest: XCTestCase {
    @MainActor func testExports() async throws {
        let stops = try Tracker.shared.container.mainContext.fetch(FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date)]))
        for s in stops { print("SIM stop \(s.date) \(s.latitude),\(s.longitude) \(s.legRaw) \(Int(s.meters))m straight=\(Int(s.location.distance(from: .init(latitude: s.fromLatitude, longitude: s.fromLongitude))))m path=\(s.path.count / 2)pts") }
        await Router.fillAddresses(for: stops.stops)
        let container = Tracker.shared.container
        let log = MileageLog(period: .day(.now), days: stops.dayLogs.suffix(1))
        for s in log.days.flatMap(\.stops) { print("SIM place: \(s.times) @ \(s.address)") }
        // Goes through the same system path as the share sheet.
        for (name, period) in [("day", Period.day(.now)), ("month", .month(.now))] {
            let source = ExportSource(period: period, container: container)
            try await export(CSVExport(source: source), .commaSeparatedText, "\(name).csv")
            try await export(PDFExport(source: source), .pdf, "\(name).pdf")
        }
    }

    /// Fills the earlier days of this month, so that History and Month have something to show.
    @MainActor func testSeed() throws {
        let context = Tracker.shared.container.mainContext
        let track = [(37.33229, -122.05757), (37.35568, -122.11452), (37.38921, -122.16173), (37.40957, -122.19575)]
        let calendar = Calendar.current
        for back in [1, 2, 4, 5, 6, 9, 11, 12] {
            let morning = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: .now))!.addingTimeInterval(9 * 3600)
            var last: Waypoint?
            for i in 0..<(2 + back % 3) {
                let date = morning.addingTimeInterval(Double(i) * 1500)
                let w = Waypoint(CLLocation(coordinate: .init(latitude: track[i].0, longitude: track[i].1), altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 5, timestamp: date), arrival: date, from: last)
                w.departure = date.addingTimeInterval(1200)
                context.insert(w); last = w
            }
            last?.isEnd = true
        }
        try context.save()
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
