import CoreTransferable
import UIKit

/// A plain text record of what tracking did, to share when something goes wrong.
/// It survives relaunches. Never log coordinates or addresses here.
@MainActor
enum DiagnosticLog {
    private static let maximumBytes = 1_000_000 // weeks of driving
    private static let url = URL.applicationSupportDirectory.appending(path: "Diagnostics.log")

    /// The app's state isn't known until launching has finished.
    private static var isLaunching = true

    static func start() {
        Task { isLaunching = false }
        UIDevice.current.isBatteryMonitoringEnabled = true
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        // Keep the newer half once the log is full.
        if let data = try? Data(contentsOf: url), data.count > maximumBytes {
            let recent = data.suffix(maximumBytes / 2)
            try? Data(recent.drop { $0 != UInt8(ascii: "\n") }.dropFirst()).write(to: url)
        }
        add("launched, \(summary)")
    }

    static func add(_ message: String) {
        let app = if isLaunching {
            "launching"
        } else {
            switch UIApplication.shared.applicationState {
            case .active: "open"
            case .inactive: "inactive"
            default: "background"
            }
        }
        let battery = Int((UIDevice.current.batteryLevel * 100).rounded())
        let line = Data("\(Date.now.formatted(.iso8601)) [\(app), battery \(battery)%] \(message)\n".utf8)
        if let file = try? FileHandle(forWritingTo: url) {
            defer { try? file.close() }
            _ = try? file.seekToEnd()
            try? file.write(contentsOf: line)
        } else {
            try? line.write(to: url)
        }
    }

    static func export() throws -> URL {
        let copy = URL.temporaryDirectory.appending(path: "Mileage Diagnostics.txt")
        let header = "\(summary), time zone \(TimeZone.current.identifier)\n\n"
        try (Data(header.utf8) + Data(contentsOf: url)).write(to: copy)
        return copy
    }

    private static var summary: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "Mileage \(version) (\(build)), iOS \(UIDevice.current.systemVersion)"
    }
}

struct DiagnosticLogExport: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .plainText) { _ in
            SentTransferredFile(try await DiagnosticLog.export())
        }
    }
}
