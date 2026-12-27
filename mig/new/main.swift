import CoreLocation
import SwiftData
let c = try ModelContainer(for: Waypoint.self, configurations: ModelConfiguration(url: URL(fileURLWithPath: "/tmp/t.store")))
let x = ModelContext(c); let all = try x.fetch(FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date)]))
print("SIM opened \(all.count) meters \(all.reduce(0) { $0 + $1.meters }) paths \(all.allSatisfy { $0.path == [1, 2, 3, 4] }) addresses \(all.last?.address ?? "nil") rates nil \(all.allSatisfy { $0.customCents == nil })")
all[3].customCents = 42; try x.save(); print("SIM rate saved \(try ModelContext(c).fetch(FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date)]))[3].customCents ?? -1)")
