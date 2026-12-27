import CoreLocation
import CoreTransferable
import SwiftData
import UniformTypeIdentifiers
import XCTest
@testable import MileageTracker
final class ExportTest: XCTestCase {
    var context: ModelContext { Tracker.shared.container.mainContext }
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
    @MainActor func testB() async throws { try await check("online") }
    @MainActor func check(_ name: String) async throws {
        for _ in 0..<2 { let t = Date.now; await Router.fillRoutes(in: context); print("SIM \(name) routes took \(Int(-t.timeIntervalSinceNow))s")
            let u = Date.now; await Router.fillAddresses(for: try all().stops); print("SIM \(name) addresses took \(Int(-u.timeIntervalSinceNow))s") }
        for w in try all() { print("SIM \(name) \(w.legRaw) \(Int(w.meters))m address=\(w.address ?? "nil")") }
        let s = ExportSource(period: .day(.now), container: Tracker.shared.container)
        await save(CSVExport(source: s), .commaSeparatedText, "\(name).csv"); await save(PDFExport(source: s), .pdf, "\(name).pdf")
        for l in try String(contentsOf: DiagnosticLog.export(), encoding: .utf8).split(separator: "\n").suffix(14) { print("SIM log \(l)") }
    }
    @MainActor func save<T: Transferable>(_ item: T, _ type: UTType, _ file: String) async {
        let p = NSItemProvider(); p.register(item); let t = Date.now
        let r: String = await withCheckedContinuation { c in _ = p.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, e in
            if let url { try? FileManager.default.copyItem(at: url, to: URL(fileURLWithPath: "/tmp/out/\(file)")) }
            c.resume(returning: url == nil ? "FAILED \(e.map { String(describing: $0).prefix(400) } ?? "")" : "ok") } }
        print("SIM export \(file): \(r) \(Int(-t.timeIntervalSinceNow))s")
    }
}
