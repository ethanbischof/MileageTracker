import Foundation

/// What a mile costs: the user's own rate, or else the current IRS business rate.
struct MileageRate: Hashable, Sendable {
    /// Update when the IRS changes it: https://www.irs.gov/tax-professionals/standard-mileage-rates
    static let irsCents = 76.0
    static let key = "customCentsPerMile"

    /// Cents per mile.
    var cents: Double

    /// Pass nil to use the IRS rate.
    init(customCents: Double?) { cents = customCents ?? Self.irsCents }

    static var saved: MileageRate {
        MileageRate(customCents: UserDefaults.standard.object(forKey: key) as? Double)
    }

    /// Dollars in whole cents, so that a day is the sum of its trips and a month the sum of its days.
    func cost(meters: Double) -> Double { (DayLog.miles(meters) * cents).rounded() / 100 }

    func cost(of trip: DayLog.Trip) -> Double {
        MileageRate(customCents: trip.customCents ?? cents).cost(meters: trip.meters)
    }

    func cost(of day: DayLog) -> Double { day.trips.reduce(0) { $0 + cost(of: $1) } }

    /// Text such as "72.5¢".
    var text: String { cents.formatted(.number.precision(.fractionLength(0...2))) + "¢" }

    static func text(dollars: Double) -> String { dollars.formatted(.currency(code: "USD")) }
}
