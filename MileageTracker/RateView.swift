import SwiftUI

/// The cost row for a summary.
struct CostRow: View {
    /// Meters for each day.
    let days: [Double]
    @AppStorage(MileageRate.key) private var customCents: Double?

    var body: some View {
        LabeledContent {
            let rate = MileageRate(customCents: customCents)
            Text(MileageRate.text(dollars: days.reduce(0) { $0 + rate.cost(meters: $1) })).monospacedDigit()
        } label: {
            Label("Cost", systemImage: "dollarsign.circle")
        }
    }
}

struct RateLink: View {
    @AppStorage(MileageRate.key) private var customCents: Double?

    var body: some View {
        NavigationLink {
            RateView()
        } label: {
            LabeledContent {
                Text(MileageRate(customCents: customCents).text)
            } label: {
                Label("Rate per Mile", systemImage: "tag")
            }
        }
    }
}

private struct RateView: View {
    @AppStorage(MileageRate.key) private var customCents: Double?
    @FocusState private var isEditing: Bool

    var body: some View {
        let irsCents = MileageRate.irsCents
        Form {
            Section {
                Toggle("Use IRS Rate", isOn: Binding(
                    get: { customCents == nil },
                    set: { customCents = $0 ? nil : irsCents }
                ))
                if customCents == nil {
                    LabeledContent("Cents per Mile", value: irsCents, format: .number)
                } else {
                    LabeledContent("Cents per Mile") {
                        TextField("Cents per Mile", value: Binding(
                            get: { customCents ?? irsCents },
                            set: { customCents = max($0, 0) }
                        ), format: .number.precision(.fractionLength(0...2)))
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .focused($isEditing)
                    }
                }
            } footer: {
                Text("The IRS rate is the current standard rate for business miles. The rate you choose applies to all days.")
            }
        }
        .navigationTitle("Rate per Mile")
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
