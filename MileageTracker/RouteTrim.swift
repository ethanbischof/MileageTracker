import Foundation

/// A change to which part of a day's route counts. Only `apply` alters the
/// waypoints, and it only marks them, so their miles and roads can be restored.
struct RouteTrim {
    /// All of the day's waypoints in order, including those trimmed earlier.
    let waypoints: [Waypoint]
    private(set) var isRestored: Bool
    var start = Date.distantPast
    var end = Date.distantPast

    init(waypoints: [Waypoint]) {
        self.waypoints = waypoints
        // Fewer than two leaves nothing to choose from, so begin with the full route.
        isRestored = waypoints.count(where: { !$0.isTrimmed }) < 2
        selectAll()
    }

    var canRestore: Bool { !isRestored && waypoints.contains(where: \.isTrimmed) }

    mutating func restore() {
        isRestored = true
        selectAll()
    }

    private mutating func selectAll() {
        start = choices.first?.date ?? .distantPast
        end = choices.last?.date ?? .distantPast
    }

    /// The waypoints the route can start or end at.
    var choices: [Waypoint] { waypoints.filter { isRestored || !$0.isTrimmed } }
    var kept: [Waypoint] { waypoints.filter(isKept) }
    /// The waypoints whose drive from the previous waypoint would count.
    var countedLegs: [Waypoint] {
        waypoints.indices.filter { isKept(waypoints[$0]) && !isLegTrimmed(at: $0) }.map { waypoints[$0] }
    }
    var meters: Double { countedLegs.reduce(0) { $0 + $1.meters } }

    private func isKept(_ waypoint: Waypoint) -> Bool {
        (isRestored || !waypoint.isTrimmed) && waypoint.date >= start && waypoint.date <= end
    }

    private func isLegTrimmed(at index: Int) -> Bool {
        // The day's first leg began the day before, so that day decides.
        index == 0 ? waypoints[0].isLegTrimmed : !isKept(waypoints[index - 1])
    }

    /// `next` is the first waypoint after this day, whose drive may have begun on it.
    func apply(next: Waypoint?) {
        let changes = waypoints.indices.map { (!isKept(waypoints[$0]), isLegTrimmed(at: $0)) }
        for (waypoint, change) in zip(waypoints, changes) {
            (waypoint.isTrimmed, waypoint.isLegTrimmed) = change
        }
        if let last = waypoints.last { next?.isLegTrimmed = last.isTrimmed }
    }
}
