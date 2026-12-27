import SwiftUI

extension View {
    /// Looks up missing addresses for these stops while the view is on screen.
    func findsAddresses(for stops: [Waypoint]) -> some View {
        modifier(AddressLookup(stops: stops))
    }
}

private struct AddressLookup: ViewModifier {
    let stops: [Waypoint]
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content.task(id: [AnyHashable(scenePhase), AnyHashable(stops.map(\.id))]) {
            // Apple limits how fast addresses can be requested, so keep trying.
            while scenePhase == .active, !Task.isCancelled {
                await Router.fillAddresses(for: stops)
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}
