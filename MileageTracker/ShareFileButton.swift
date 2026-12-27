import SwiftUI

/// Creates a file, with a progress indicator in place of the icon, then opens
/// the share sheet. ShareLink isn't used because it creates the file while the
/// share sheet is waiting for it, which can freeze the app.
struct ShareFileButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let makeFile: @MainActor () async throws -> URL

    @State private var isWorking = false
    @State private var file: SharedFile?
    @State private var showsError = false

    var body: some View {
        Button {
            isWorking = true
            Task {
                defer { isWorking = false }
                do {
                    file = SharedFile(url: try await makeFile())
                } catch {
                    let error = error as NSError
                    DiagnosticLog.add("export failed: \(error.domain) \(error.code)")
                    showsError = true
                }
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                if isWorking {
                    ProgressView()
                } else {
                    Image(systemName: systemImage)
                }
            }
        }
        .disabled(isWorking)
        .accessibilityValue(isWorking ? Text("In progress") : Text(verbatim: ""))
        .sheet(item: $file) { file in
            ShareSheet(url: file.url)
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
        .alert("Couldn’t Create File", isPresented: $showsError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Check your internet connection, then try again.")
        }
    }
}

private struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
