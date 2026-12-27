import MapKit
import SwiftData
import UIKit

extension MileageLog {
    @MainActor
    init(period: Period, in context: ModelContext) throws {
        self.init(period: period, days: try context.fetch(Waypoint.during(period)).dayLogs, rate: .saved)
    }

    // Both run off the main thread, so the app stays responsive.

    @concurrent
    func csvFile() async throws -> URL {
        let url = URL.temporaryDirectory.appending(path: period.fileName + ".csv")
        try Data(csv.utf8).write(to: url)
        return url
    }

    @concurrent
    func pdfFile() async throws -> URL {
        let url = URL.temporaryDirectory.appending(path: period.fileName + ".pdf")
        try await pdf().write(to: url)
        return url
    }
}

private extension MileageLog {
    func pdf() async throws -> Data {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        let mapFrame = CGRect(x: 36, y: 120, width: 540, height: 636)
        let map = try await mapImage(size: mapFrame.size)

        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            let title = "Mileage for " + period.title
            title.draw(at: CGPoint(x: 36, y: 36), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 22)])

            var summary = String(format: "%.1f miles", miles)
            if case .day = period, let first = entries.first, let last = entries.last {
                summary += ", \(first.date.formatted(date: .omitted, time: .shortened))"
                    + " to \(last.date.formatted(date: .omitted, time: .shortened))"
            }
            summary.draw(at: CGPoint(x: 36, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 16)])
            let hasOwnRates = days.flatMap(\.trips).contains { $0.customCents != nil }
            (MileageRate.text(dollars: cost) + (hasOwnRates ? ", rates vary by trip" : " at \(rate.text) per mile"))
                .draw(at: CGPoint(x: 36, y: 94), withAttributes: [.font: UIFont.systemFont(ofSize: 16)])
            map.draw(in: mapFrame)
            if case .month = period { drawDays(in: context) }
            drawTrips(in: context, page: page)
            drawStops(in: context, page: page)
        }
    }

    /// One page: even 31 days and the total fit.
    func drawDays(in context: UIGraphicsPDFRendererContext) {
        context.beginPage()
        "Miles and Cost per Day".draw(at: CGPoint(x: 36, y: 36), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 18)])
        var y = 72.0
        func drawRow(_ label: String, _ miles: Double, _ cost: Double, font: UIFont) {
            label.draw(at: CGPoint(x: 36, y: y), withAttributes: [.font: font])
            for (text, right) in [(String(format: "%.1f", miles), 300.0), (MileageRate.text(dollars: cost), 400)] {
                let width = text.size(withAttributes: [.font: font]).width
                text.draw(at: CGPoint(x: right - width, y: y), withAttributes: [.font: font])
            }
            y += 20
        }
        for day in days {
            drawRow(day.title, day.miles, rate.cost(of: day), font: .monospacedDigitSystemFont(ofSize: 12, weight: .regular))
        }
        drawRow("Total", miles, cost, font: .monospacedDigitSystemFont(ofSize: 12, weight: .bold))
    }

    func drawTrips(in context: UIGraphicsPDFRendererContext, page: CGRect) {
        let body = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        let bold = UIFont.boldSystemFont(ofSize: 12)
        var y = page.maxY
        func drawRow(_ label: String, _ values: [String], font: UIFont) {
            label.draw(at: CGPoint(x: 36, y: y), withAttributes: [.font: font])
            for (text, right) in zip(values, [330.0, 420, 510]) {
                let width = text.size(withAttributes: [.font: font]).width
                text.draw(at: CGPoint(x: right - width, y: y), withAttributes: [.font: font])
            }
            y += 20
        }
        for day in days where !day.trips.isEmpty {
            for (index, trip) in day.trips.enumerated() {
                let isNewPage = y + 50 > page.maxY - 36
                if isNewPage {
                    context.beginPage()
                    "Trips".draw(at: CGPoint(x: 36, y: 36), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 18)])
                    y = 72
                    drawRow("Time", ["Miles", "Rate", "Cost"], font: bold)
                }
                if case .month = period, index == 0 || isNewPage {
                    y += 6
                    drawRow(day.title, [], font: bold)
                }
                drawRow(trip.times, [String(format: "%.1f", DayLog.miles(trip.meters)),
                                     MileageRate(customCents: trip.customCents ?? rate.cents).text,
                                     MileageRate.text(dollars: rate.cost(of: trip))], font: body)
            }
        }
    }

    func drawStops(in context: UIGraphicsPDFRendererContext, page: CGRect) {
        let heading: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 18)]
        let dayHeading: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 13)]
        let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12)]
        var y = page.maxY
        for day in days {
            // A month's stops are grouped under their day.
            var title: String?
            if case .month = period { title = day.title }
            for stop in day.stops {
                let addressFrame = CGRect(x: 200, y: 0, width: page.width - 236, height: .greatestFiniteMagnitude)
                let height = ceil(stop.address.boundingRect(with: addressFrame.size, options: .usesLineFragmentOrigin,
                                                            attributes: body, context: nil).height)
                if y + height + (title == nil ? 0 : 34) > page.maxY - 36 {
                    context.beginPage()
                    "Stops".draw(at: CGPoint(x: 36, y: 36), withAttributes: heading)
                    y = 72
                }
                if let text = title {
                    if y > 72 { y += 10 }
                    text.draw(at: CGPoint(x: 36, y: y), withAttributes: dayHeading)
                    y += 24
                    title = nil
                }
                stop.times.draw(at: CGPoint(x: 36, y: y), withAttributes: body)
                stop.address.draw(in: CGRect(x: 200, y: y, width: addressFrame.width, height: height), withAttributes: body)
                y += height + 10
            }
        }
    }

    func mapImage(size: CGSize) async throws -> UIImage {
        let lines = entries.map { entry in
            stride(from: 0, to: entry.path.count - 1, by: 2).map {
                CLLocationCoordinate2D(latitude: entry.path[$0], longitude: entry.path[$0 + 1])
            }
        }
        let bounds = lines.joined().reduce(MKMapRect.null) {
            $0.union(MKMapRect(origin: MKMapPoint($1), size: MKMapSize(width: 0, height: 0)))
        }
        // Leave a margin, and don't zoom in absurdly far on a very short day.
        let margin = max(bounds.width, bounds.height, 5000) * 0.1

        let options = MKMapSnapshotter.Options()
        options.size = size
        options.mapRect = bounds.insetBy(dx: -margin, dy: -margin)
        options.traitCollection = UITraitCollection { traits in
            traits.userInterfaceStyle = .light
            traits.displayScale = 2
        }
        let snapshot = try await MKMapSnapshotter(options: options).start()

        return UIGraphicsImageRenderer(size: size).image { _ in
            snapshot.image.draw(at: .zero)
            UIColor.systemBlue.setStroke()
            for line in lines where line.count > 1 {
                let path = UIBezierPath()
                path.lineWidth = 4
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                path.move(to: snapshot.point(for: line[0]))
                line.dropFirst().forEach { path.addLine(to: snapshot.point(for: $0)) }
                path.stroke()
            }
            UIColor.white.setFill()
            for entry in entries where entry.stop != nil {
                let center = snapshot.point(for: CLLocationCoordinate2D(latitude: entry.latitude, longitude: entry.longitude))
                let dot = UIBezierPath(arcCenter: center, radius: 5, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
                dot.lineWidth = 3
                dot.fill()
                dot.stroke()
            }
        }
    }
}

private extension DayLog {
    var title: String { day.formatted(.dateTime.weekday(.wide).month(.wide).day()) }
}
