import CoreTransferable
import MapKit
import UIKit

// The files are only created once a share destination is picked.

struct CSVExport: Transferable {
    let log: DayLog

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { export in
            let url = URL.temporaryDirectory.appending(path: export.log.fileName + ".csv")
            try Data(export.log.csv.utf8).write(to: url)
            return SentTransferredFile(url)
        }
    }
}

struct PDFExport: Transferable {
    let log: DayLog

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .pdf) { export in
            let url = URL.temporaryDirectory.appending(path: export.log.fileName + ".pdf")
            try await export.log.pdf().write(to: url)
            return SentTransferredFile(url)
        }
    }
}

private extension DayLog {
    @MainActor
    func pdf() async throws -> Data {
        let page = CGRect(x: 0, y: 0, width: 612, height: 792) // US Letter
        let mapFrame = CGRect(x: 36, y: 120, width: 540, height: 636)
        let map = try await mapImage(size: mapFrame.size)

        return UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            let title = "Mileage for " + day.formatted(date: .long, time: .omitted)
            title.draw(at: CGPoint(x: 36, y: 36), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 22)])

            var summary = String(format: "%.1f miles", miles)
            if let first = entries.first, let last = entries.last {
                summary += ", \(first.date.formatted(date: .omitted, time: .shortened))"
                    + " to \(last.date.formatted(date: .omitted, time: .shortened))"
            }
            summary.draw(at: CGPoint(x: 36, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 16)])
            map.draw(in: mapFrame)
            drawStops(in: context, page: page)
        }
    }

    func drawStops(in context: UIGraphicsPDFRendererContext, page: CGRect) {
        let heading: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 18)]
        let body: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 12)]
        var y = page.maxY
        for stop in stops {
            let addressFrame = CGRect(x: 200, y: 0, width: page.width - 236, height: .greatestFiniteMagnitude)
            let height = ceil(stop.address.boundingRect(with: addressFrame.size, options: .usesLineFragmentOrigin,
                                                        attributes: body, context: nil).height)
            if y + height > page.maxY - 36 {
                context.beginPage()
                "Stops".draw(at: CGPoint(x: 36, y: 36), withAttributes: heading)
                y = 72
            }
            stop.times.draw(at: CGPoint(x: 36, y: y), withAttributes: body)
            stop.address.draw(in: CGRect(x: 200, y: y, width: addressFrame.width, height: height), withAttributes: body)
            y += height + 10
        }
    }

    @MainActor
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
