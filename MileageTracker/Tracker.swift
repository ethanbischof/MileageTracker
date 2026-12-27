import CoreLocation
import Observation
import SwiftData

/// Saves one accurate GPS fix every few minutes while moving.
///
/// iOS suspends background apps, so a plain timer would not fire. Instead,
/// location updates stay on at a coarse, low-power setting, which keeps the app
/// alive, and accuracy is raised briefly each time a fix is due.
@MainActor
@Observable
final class Tracker: NSObject, CLLocationManagerDelegate {
    static let shared = Tracker()

    private static let interval: TimeInterval = 60
    private static let minimumMove: CLLocationDistance = 150
    private static let goodAccuracy: CLLocationAccuracy = 30
    private static let fixTimeout: TimeInterval = 30
    private static let idleAccuracy = kCLLocationAccuracyHundredMeters

    let container: ModelContainer
    private(set) var isOn = UserDefaults.standard.bool(forKey: "isOn")
    private(set) var authorization: CLAuthorizationStatus
    private(set) var isPrecise: Bool

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var last: CLLocation?
    @ObservationIgnored private var fixStarted: Date?
    @ObservationIgnored private var bestFix: CLLocation?

    private override init() {
        do {
            container = try ModelContainer(for: Stop.self)
        } catch {
            fatalError("Could not open the mileage database: \(error)")
        }
        authorization = manager.authorizationStatus
        isPrecise = manager.accuracyAuthorization == .fullAccuracy
        super.init()

        manager.delegate = self
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true

        if isOn {
            var latest = FetchDescriptor<Stop>(sortBy: [SortDescriptor(\.date, order: .reverse)])
            latest.fetchLimit = 1
            let stop = try? container.mainContext.fetch(latest).first
            // Only continue the same drive: the last stop may predate this session.
            if let stop, stop.date >= startedAt { last = stop.location }
            startUpdates()
        }
    }

    private var startedAt: Date {
        Date(timeIntervalSince1970: UserDefaults.standard.double(forKey: "startedAt"))
    }

    func toggle() {
        isOn ? stop() : start()
    }

    private func start() {
        UserDefaults.standard.set(Date.now.timeIntervalSince1970, forKey: "startedAt")
        UserDefaults.standard.set(true, forKey: "isOn")
        isOn = true
        last = nil
        if authorization == .notDetermined { manager.requestAlwaysAuthorization() }
        startUpdates()
    }

    private func stop() {
        // Capture where the last drive ended, even if the next fix wasn't due yet.
        let recent = [bestFix, manager.location].compactMap { $0 }
            .filter { isUsable($0) && $0.horizontalAccuracy <= 100 }
            .max { $0.timestamp < $1.timestamp }
        if let recent, hasMoved(to: recent) { save(recent) }

        UserDefaults.standard.set(false, forKey: "isOn")
        isOn = false
        endFix()
        manager.stopUpdatingLocation()
        manager.stopMonitoringSignificantLocationChanges()
    }

    private func startUpdates() {
        endFix()
        manager.startUpdatingLocation()
        // Lets iOS relaunch the app if it was closed to free up memory.
        manager.startMonitoringSignificantLocationChanges()
    }

    // MARK: Fixes

    private func handle(_ location: CLLocation) {
        guard isOn, isUsable(location) else { return }

        guard let fixStarted else {
            let due = last.map { location.timestamp.timeIntervalSince($0.timestamp) >= Self.interval } ?? true
            if due, hasMoved(to: location) {
                self.fixStarted = .now
                manager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
            }
            return
        }

        // Prefer the newer reading on a tie, since the car is probably moving.
        if location.horizontalAccuracy <= (bestFix?.horizontalAccuracy ?? .infinity) {
            bestFix = location
        }
        guard let bestFix else { return }
        let timedOut = Date.now.timeIntervalSince(fixStarted) > Self.fixTimeout
        if bestFix.horizontalAccuracy <= Self.goodAccuracy || timedOut {
            if hasMoved(to: bestFix) { save(bestFix) }
            endFix()
        }
    }

    private func isUsable(_ location: CLLocation) -> Bool {
        // Ignores invalid, cached and very rough readings.
        location.horizontalAccuracy >= 0
            && location.horizontalAccuracy <= 500
            && location.timestamp >= startedAt
            && location.timestamp.timeIntervalSinceNow > -60
    }

    private func hasMoved(to location: CLLocation) -> Bool {
        guard let last else { return true }
        return location.timestamp > last.timestamp
            && location.distance(from: last) > max(Self.minimumMove, location.horizontalAccuracy)
    }

    private func endFix() {
        fixStarted = nil
        bestFix = nil
        manager.desiredAccuracy = Self.idleAccuracy
    }

    private func save(_ location: CLLocation) {
        simLog("SAVE")
        container.mainContext.insert(Stop(location, from: last))
        try? container.mainContext.save()
        last = location
    }

    // MARK: CLLocationManagerDelegate (called on the main thread)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated {
            for location in locations {
                simLog("update age=\(Int(-location.timestamp.timeIntervalSinceNow)) acc=\(location.horizontalAccuracy) want=\(self.manager.desiredAccuracy) fixing=\(fixStarted != nil) moved=\(hasMoved(to: location)) usable=\(isUsable(location))")
                handle(location)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        simLog("ERROR \(error)")
        // Temporary failures such as tunnels; Core Location keeps trying.
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        MainActor.assumeIsolated {
            authorization = self.manager.authorizationStatus
            isPrecise = self.manager.accuracyAuthorization == .fullAccuracy
            simLog("auth \(authorization.rawValue)")
            if isOn { startUpdates() }
        }
    }
}

func simLog(_ text: String) {
    let line = Data("\(Date.now.formatted(date: .omitted, time: .standard)) \(text)\n".utf8)
    let url = URL(filePath: "/tmp/out/loc.log")
    if let h = try? FileHandle(forWritingTo: url) { h.seekToEndOfFile(); h.write(line); try? h.close() } else { try? line.write(to: url) }
}
