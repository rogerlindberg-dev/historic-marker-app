import SwiftUI

struct HistoryView: View {
    @Environment(HistoryStore.self) private var history
    @Environment(MarkerStore.self) private var store
    @State private var confirmClear = false

    var body: some View {
        NavigationStack {
            Group {
                if history.entries.isEmpty {
                    ContentUnavailableView(
                        "Nothing heard yet",
                        systemImage: "speaker.slash",
                        description: Text("Markers you say yes to will be listed here."))
                } else {
                    List(history.entries.reversed()) { entry in
                        if let marker = store.marker(id: entry.markerID) {
                            NavigationLink {
                                MarkerDetailView(marker: marker)
                            } label: {
                                row(entry)
                            }
                        } else {
                            row(entry)
                        }
                    }
                }
            }
            .navigationTitle("Heard")
            .toolbar {
                if !history.entries.isEmpty {
                    Button("Clear") { confirmClear = true }
                }
            }
            .confirmationDialog("Clear the list of markers you've heard?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear History", role: .destructive) { history.clear() }
            } message: {
                Text("Markers you've heard will be offered again on future drives.")
            }
        }
    }

    private func row(_ entry: HeardMarker) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.headline)
            Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}
