import SwiftUI

/// The cost row for a summary.
struct CostRow: View {
    let days: [DayLog]
    var liveMeters = 0.0
    @AppStorage(MileageRate.key) private var customCents: Double?

    var body: some View {
        LabeledContent {
            let rate = MileageRate(customCents: customCents)
            let live = MileageRate(customCents: days.last?.openTrip?.customCents ?? customCents).cost(meters: liveMeters)
            Text(MileageRate.text(dollars: days.reduce(live) { $0 + rate.cost(of: $1) })).monospacedDigit()
        } label: {
            Label("Cost", systemImage: "dollarsign.circle")
        }
    }
}

struct RateLink: View {
    @AppStorage(MileageRate.key) private var customCents: Double?

    var body: some View {
        NavigationLink {
            RateForm(
                title: "Rate per Mile",
                toggle: "Use IRS Rate",
                footer: "The IRS rate is the current standard rate for business miles. The rate you choose applies to all trips, except those with their own rate.",
                defaultCents: MileageRate.irsCents,
                customCents: $customCents
            ) {}
        } label: {
            LabeledContent {
                Text(MileageRate(customCents: customCents).text)
            } label: {
                Label("Rate per Mile", systemImage: "tag")
            }
        }
    }
}

/// Lets the user replace a default rate with their own.
struct RateForm<Header: View>: View {
    let title: LocalizedStringKey
    let toggle: LocalizedStringKey
    let footer: LocalizedStringKey
    let defaultCents: Double
    @Binding var customCents: Double?
    @ViewBuilder let header: Header
    @FocusState private var isEditing: Bool

    var body: some View {
        Form {
            header
            Section {
                Toggle(toggle, isOn: Binding(
                    get: { customCents == nil },
                    set: { customCents = $0 ? nil : defaultCents }
                ))
                LabeledContent("Cents per Mile") {
                    if customCents == nil {
                        Text(defaultCents, format: .number.precision(.fractionLength(0...2)))
                    } else {
                        TextField("Cents per Mile", value: Binding(
                            get: { customCents ?? defaultCents },
                            set: { customCents = max($0, 0) }
                        ), format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($isEditing)
                    }
                }
            } footer: {
                Text(footer)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isEditing {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { isEditing = false }
                }
            }
        }
    }
}
