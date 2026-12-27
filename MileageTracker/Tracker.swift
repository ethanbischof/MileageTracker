import CoreLocation
import Observation
import SwiftData
import UIKit
import WidgetKit

/// Saves one accurate GPS fix every few minutes while moving.
///
/// iOS suspends background apps, so a plain timer would not fire. Instead,
/// one location manager stays on at a coarse, low-power setting, which keeps the
/// app alive, and a second one requests a single accurate fix when one is due.
/// (Changing the accuracy of a running manager can silently stop its updates.)
@MainActor
@Observable
final class Tracker: NSObject, CLLocationManagerDelegate {
    static let shared = Tracker()

    private static let interval: TimeInterval = 3 * 60
    /// How often the distance is brought up to date while the app is open.
    private static let liveInterval: TimeInterval = 15
    private static let minimumMove: CLLocationDistance = 150

    let container: ModelContainer
    private(set) var state = TrackingStatus.saved.state
    private(set) var startedAt = TrackingStatus.saved.startedAt
    private(set) var authorization: CLAuthorizationStatus
    private(set) var isPrecise: Bool
    /// The drive since the last saved fix. Only kept up to date while the app is open.
    private(set) var liveMeters: CLLocationDistance = 0

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private nonisolated(unsafe) let fixManager = CLLocationManager()
    @ObservationIgnored private var resumedAt = TrackingStatus.saved.resumedAt
    /// The latest saved fix since tracking was started or resumed.
    @ObservationIgnored private var last: Waypoint?
    /// Where the car last came to rest, or its latest position if it's moving.
    @ObservationIgnored private var anchor: CLLocation?
    @ObservationIgnored private var hasRestFix = false
    @ObservationIgnored private var fixStarted: Date?
    /// The requested fix only updates `liveMeters`; it isn't due to be saved.
    @ObservationIgnored private var isLiveFix = false
    @ObservationIgnored private var liveUpdated = Date.distantPast
    @ObservationIgnored private var routing: Task<Void, Never>?
    /// Coarse updates since the last saved fix, for the diagnostic log.
    @ObservationIgnored private var updates = 0
    @ObservationIgnored private var widgetRefreshed = Date.distantPast

    private override init() {
        do {
            container = try ModelContainer(for: Waypoint.self)
        } catch {
            fatalError("Could not open the mileage database: \(error)")
        }
        authorization = manager.authorizationStatus
        isPrecise = manager.accuracyAuthorization == .fullAccuracy
        super.init()
        DiagnosticLog.start()
        DiagnosticLog.add("tracking \(state), \(access)")

        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.activityType = .automotiveNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.pausesLocationUpdatesAutomatically = false
        manager.allowsBackgroundLocationUpdates = true

        fixManager.delegate = self
        fixManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        fixManager.allowsBackgroundLocationUpdates = true

        if state == .on {
            var latest = FetchDescriptor<Waypoint>(sortBy: [SortDescriptor(\.date, order: .reverse)])
            latest.fetchLimit = 1
            // Only continue the same drive: the latest fix may be from before it.
            last = (try? container.mainContext.fetch(latest))?.first { $0.date >= resumedAt }
            startUpdates()
            // Whether iOS opened the app in the background isn't known until launching has finished.
            Task { updateIndicator() }
        }
    }

    private var access: String {
        let name = switch authorization {
        case .notDetermined: "not asked"
        case .restricted: "restricted"
        case .denied: "denied"
        case .authorizedWhenInUse: "while using"
        case .authorizedAlways: "always"
        @unknown default: "unknown"
        }
        return "location access: \(name), precise: \(isPrecise)"
    }

    /// Location is off for this app or the whole iPhone, so only Settings can turn it on.
    var isDenied: Bool { authorization == .denied || authorization == .restricted }

    func set(_ newState: TrackingState) {
        guard newState != state, !(state == .off && newState == .paused) else { return }
        if newState == .on, isDenied {
            DiagnosticLog.add("can't turn on, \(access)")
            return
        }
        DiagnosticLog.add("tracking \(state) -> \(newState)")
        if state == .on { finishDrive() }
        if state == .off { startedAt = .now }
        state = newState
        if state == .on {
            resumedAt = .now
            if authorization == .notDetermined { manager.requestAlwaysAuthorization() }
            startUpdates()
        }
        updateWidget()
    }

    private func finishDrive() {
        // Capture where the drive ended, even if the next fix wasn't due yet.
        if let location = manager.location { saveIfMoved(location) }
        last?.isEnd = true
        try? container.mainContext.save()
        last = nil
        liveMeters = 0
        anchor = nil

        fixStarted = nil
        fixManager.stopUpdatingLocation()
        manager.stopUpdatingLocation()
        manager.stopMonitoringSignificantLocationChanges()
    }

    private func startUpdates() {
        fixStarted = nil
        updateIndicator()
        manager.startUpdatingLocation()
        // Lets iOS relaunch the app if it was closed to free up memory.
        manager.startMonitoringSignificantLocationChanges()
    }

    /// The large location indicator is only shown for tracking that started in the
    /// background, such as from the widget, because iOS may cut that short without it.
    /// (Without Always permission, iOS always shows it.)
    private func updateIndicator() {
        let shows = UIApplication.shared.applicationState == .background
        guard shows != manager.showsBackgroundLocationIndicator else { return }
        manager.showsBackgroundLocationIndicator = shows
        DiagnosticLog.add("location indicator \(shows ? "shown" : "hidden")")
    }

    /// Restarts updates that began in the background now that the app is open, to hide the indicator.
    func appDidOpen() {
        guard state == .on, manager.showsBackgroundLocationIndicator else { return }
        manager.stopUpdatingLocation()
        startUpdates()
    }

    // MARK: Widget

    /// Saves the current status for the widget and refreshes it if needed.
    func updateWidget() {
        let today = Calendar.current.startOfDay(for: .now)
        let waypoints = (try? container.mainContext.fetch(
            FetchDescriptor<Waypoint>(predicate: #Predicate { $0.date >= today }))) ?? []
        let old = TrackingStatus.saved
        let new = TrackingStatus(state: state, startedAt: startedAt, resumedAt: resumedAt,
                                 canStartInBackground: authorization == .authorizedAlways,
                                 milesDate: today, miles: waypoints.reduce(0) { $0 + $1.countedMeters } / 1609.344)
        guard new != old else { return }
        TrackingStatus.saved = new

        // iOS limits widget refreshes per day, so new miles alone only refresh it
        // every 15 minutes while the app is in the background.
        let urgent = new.state != old.state || new.canStartInBackground != old.canStartInBackground
            || UIApplication.shared.applicationState == .active
        if urgent || Date.now.timeIntervalSince(widgetRefreshed) > 15 * 60 {
            widgetRefreshed = .now
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Fixes

    private func handle(_ location: CLLocation) {
        updates += 1
        guard state == .on, isUsable(location) else { return }
        if !isNear(location, anchor, within: Self.minimumMove) {
            anchor = location
            hasRestFix = false
        }

        // Get an accurate fix once the car has come to rest, to pin down the stop.
        if let anchor, !hasRestFix, location.timestamp.timeIntervalSince(anchor.timestamp) >= 90 {
            hasRestFix = true
            requestFix()
            return
        }

        if let last {
            // Once parked, ask for a clearer move so GPS jitter doesn't end the stop.
            let elapsed = location.timestamp.timeIntervalSince(last.date)
            let isResting = last.departure == nil && elapsed > Self.interval
            if isNear(location, last.location, within: isResting ? 250 : Self.minimumMove) {
                liveMeters = 0
                return
            }
            if last.departure == nil { last.departure = location.timestamp }
            if elapsed < Self.interval {
                if UIApplication.shared.applicationState == .active,
                   Date.now.timeIntervalSince(liveUpdated) >= Self.liveInterval { requestFix(live: true) }
                return
            }
        }
        requestFix()
    }

    private func requestFix(live: Bool = false) {
        // A fix that is due to be saved takes over from a live one.
        if !live { isLiveFix = false }
        // One request at a time, but don't wait forever for a lost answer.
        if let fixStarted, Date.now.timeIntervalSince(fixStarted) < 60 { return }
        if fixStarted != nil { DiagnosticLog.add("fix timed out, asking again") }
        fixStarted = .now
        isLiveFix = live
        fixManager.requestLocation()
    }

    private func finishFix(_ location: CLLocation?) {
        guard state == .on, fixStarted != nil else { return }
        fixStarted = nil
        if isLiveFix {
            liveUpdated = .now
            if let location, isUsable(location) { updateLiveDistance(to: location) }
            return
        }
        // Without an accurate fix, such as in a garage, the coarse location will do.
        if let location = location ?? manager.location { saveIfMoved(location) }
    }

    private func saveIfMoved(_ location: CLLocation) {
        guard isUsable(location) else {
            DiagnosticLog.add("fix ignored, accuracy \(Int(location.horizontalAccuracy)) m, "
                + "age \(Int(-location.timestamp.timeIntervalSinceNow)) s")
            return
        }
        let arrival = isNear(location, anchor, within: Self.minimumMove) ? anchor!.timestamp : location.timestamp
        if let last {
            if location.timestamp <= last.date || isNear(location, last.location, within: 50) { return }
            if last.departure == nil { last.departure = max(arrival, last.date) }
        }
        let waypoint = Waypoint(location, arrival: arrival, from: last)
        container.mainContext.insert(waypoint)
        do {
            try container.mainContext.save()
        } catch {
            DiagnosticLog.add("saving failed: \(error)")
        }
        DiagnosticLog.add("saved fix, accuracy \(Int(location.horizontalAccuracy)) m, "
            + "\(Int(waypoint.meters)) m from the last one, \(updates) updates since")
        updates = 0
        last = waypoint
        liveMeters = 0
        fillRoutes()
        updateWidget()
    }

    /// Finds the roads for new fixes right away, also in the background. What
    /// can't be looked up now, such as without a connection, is retried later.
    func fillRoutes() {
        guard routing == nil else { return }
        routing = Task {
            await Router.fillRoutes(in: container.mainContext)
            routing = nil
            updateWidget()
        }
    }

    private func updateLiveDistance(to location: CLLocation) {
        guard let last else { return }
        Task {
            let straight = location.distance(from: last.location)
            let route = try? await Router.route(from: last.location, to: location,
                                                seconds: location.timestamp.timeIntervalSince(last.date))
            // A newer fix may have been saved, or tracking stopped, in the meantime.
            if self.last === last { liveMeters = max(route?.distance ?? 0, straight) }
        }
    }

    private func isUsable(_ location: CLLocation) -> Bool {
        // Ignores invalid, cached and very rough readings.
        location.horizontalAccuracy >= 0
            && location.horizontalAccuracy <= 500
            && location.timestamp >= resumedAt
            && location.timestamp.timeIntervalSinceNow > -60
    }

    private func isNear(_ location: CLLocation, _ other: CLLocation?, within radius: CLLocationDistance) -> Bool {
        guard let other else { return false }
        return location.distance(from: other) <= max(radius, location.horizontalAccuracy)
    }

    // MARK: CLLocationManagerDelegate (called on the main thread)

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        let isFix = manager === fixManager
        MainActor.assumeIsolated {
            isFix ? finishFix(location) : handle(location)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // The continuous manager keeps trying by itself after temporary failures.
        let isFix = manager === fixManager
        MainActor.assumeIsolated {
            DiagnosticLog.add("\(isFix ? "fix" : "updates") failed: \((error as NSError).domain) \((error as NSError).code)")
            if isFix { finishFix(nil) }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager !== fixManager else { return }
        MainActor.assumeIsolated {
            authorization = self.manager.authorizationStatus
            isPrecise = self.manager.accuracyAuthorization == .fullAccuracy
            DiagnosticLog.add(access)
            if state == .on {
                // Don't claim to be tracking without access, such as after Don't Allow.
                if isDenied || authorization == .notDetermined { set(.off) } else { startUpdates() }
            }
            updateWidget()
        }
    }
}
