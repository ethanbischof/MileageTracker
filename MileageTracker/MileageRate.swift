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

    /// Dollars for one day, in whole cents so that a month is the sum of its days.
    func cost(meters: Double) -> Double { (DayLog.miles(meters) * cents).rounded() / 100 }

    /// Text such as "72.5¢".
    var text: String { cents.formatted(.number.precision(.fractionLength(0...2))) + "¢" }

    static func text(dollars: Double) -> String { dollars.formatted(.currency(code: "USD")) }
}
