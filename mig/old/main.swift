import CoreLocation
import SwiftData
let c = try ModelContainer(for: Waypoint.self, configurations: ModelConfiguration(url: URL(fileURLWithPath: "/tmp/t.store")))
let x = ModelContext(c); var last: Waypoint?
for i in 0..<20 { let l = CLLocation(coordinate: .init(latitude: 37 + Double(i)/100, longitude: -122), altitude: 0, horizontalAccuracy: 5, verticalAccuracy: 1, timestamp: Date(timeIntervalSince1970: 1.79e9 + Double(i)*300))
  let w = Waypoint(l, arrival: l.timestamp, from: last); w.path = [1, 2, 3, 4]; w.address = "Stop \(i)"; x.insert(w); last = w }
try x.save(); print("SIM saved \(try x.fetchCount(FetchDescriptor<Waypoint>())) meters \(try x.fetch(FetchDescriptor<Waypoint>()).reduce(0) { $0 + $1.meters })")
