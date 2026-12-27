import CoreLocation
import SwiftData
import XCTest
@testable import MileageTracker
final class ExportTest: XCTestCase {
    @MainActor var context: ModelContext { Tracker.shared.container.mainContext }
    @MainActor func all() throws -> [Waypoint] { try context.fetch(FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date)])) }
    @MainActor func testA() async throws {
        var last: Waypoint?
        for (i, p) in [(37.3349, -122.0090), (37.3230, -122.0322), (37.3688, -122.0363), (37.3894, -122.0819)].enumerated() {
            let d = Date.now.addingTimeInterval(Double(i - 4) * 900)
            let w = Waypoint(CLLocation(coordinate: .init(latitude: p.0, longitude: p.1), altitude: 0, horizontalAccuracy: 10, verticalAccuracy: 1, timestamp: d), arrival: d, from: last)
            w.departure = d.addingTimeInterval(400); context.insert(w); last = w
        }
        last?.isEnd = true; try context.save(); try await check("offline")
    }
    @MainActor func testB() async throws { if try all().isEmpty { try await testA() }; try await check("online") }
    @MainActor func check(_ name: String) async throws {
        for _ in 0..<2 { let t = Date.now; await Router.fillRoutes(in: context); print("SIM \(name) routes took \(Int(-t.timeIntervalSinceNow))s")
            let u = Date.now; await Router.fillAddresses(for: try all().stops); print("SIM \(name) addresses took \(Int(-u.timeIntervalSinceNow))s") }
        for w in try all() { print("SIM \(name) \(w.legRaw) \(Int(w.meters))m address=\(w.address ?? "nil")") }
        let log = try MileageLog(period: .day(.now), in: context)
        await save("\(name).csv") { try await log.csvFile() }; await save("\(name).pdf") { try await log.pdfFile() }
        for l in try String(contentsOf: DiagnosticLog.export(), encoding: .utf8).split(separator: "\n").suffix(14) { print("SIM log \(l)") }
    }
    @MainActor func save(_ file: String, _ make: () async throws -> URL) async {
        let t = Date.now; var r = "ok"
        do { try FileManager.default.copyItem(at: try await make(), to: URL(fileURLWithPath: "/tmp/out/\(file)")) } catch { r = "FAILED \(error)" }
        print("SIM export \(file): \(r.prefix(300)) \(Int(-t.timeIntervalSinceNow))s")
    }
}

