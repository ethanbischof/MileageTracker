import SwiftUI
import WidgetKit

@main
struct MileageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Mileage", provider: Provider()) { entry in
            MileageWidgetView(entry: entry)
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Mileage")
        .description("See today's miles, and start or stop tracking.")
        .supportedFamilies([.systemSmall])
    }
}

struct Entry: TimelineEntry {
    var date: Date
    var status: TrackingStatus
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: .now, status: TrackingStatus())
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, status: .saved))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // The app refreshes the widget itself; the second entry resets the miles at midnight.
        let status = TrackingStatus.saved
        let midnight = Calendar.current.startOfDay(for: .now.addingTimeInterval(24 * 60 * 60))
        completion(Timeline(entries: [Entry(date: .now, status: status), Entry(date: midnight, status: status)],
                            policy: .never))
    }
}

struct MileageWidgetView: View {
    let entry: Entry

    var body: some View {
        let state = entry.status.state
        VStack(alignment: .leading) {
            Group {
                switch state {
                case .off: Label("Off", systemImage: "location.slash").foregroundStyle(.secondary)
                case .on: Label("Tracking", systemImage: "location.fill").foregroundStyle(.tint)
                case .paused: Label("Paused", systemImage: "pause.fill").foregroundStyle(.orange)
                }
            }
            .font(.subheadline.weight(.semibold))
            Spacer()
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(entry.status.miles(on: entry.date), format: .number.precision(.fractionLength(1)))
                    .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                    .minimumScaleFactor(0.6)
                Text("mi").font(.headline).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer()
            if entry.status.canStartInBackground {
                HStack {
                    switch state {
                    case .off:
                        button("Start", icon: "play.fill", sets: .on)
                    case .on:
                        button("Pause", icon: "pause.fill", sets: .paused).tint(.orange)
                        button("Stop", icon: "stop.fill", sets: .off).tint(.red)
                    case .paused:
                        button("Resume", icon: "play.fill", sets: .on)
                        button("Stop", icon: "stop.fill", sets: .off).tint(.red)
                    }
                }
                .buttonStyle(.bordered)
                .labelStyle(.iconOnly)
            } else {
                // Without Always permission, iOS only lets tracking start from the app.
                Text("Tap to Set Up").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func button(_ title: LocalizedStringKey, icon: String, sets state: TrackingState) -> some View {
        Button(intent: SetTrackingIntent(state)) {
            Label(title, systemImage: icon).frame(maxWidth: .infinity)
        }
    }
}
