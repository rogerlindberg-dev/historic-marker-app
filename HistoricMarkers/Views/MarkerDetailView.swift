import SwiftUI

struct MarkerDetailView: View {
    @Environment(DriveCoordinator.self) private var drive
    @Environment(MarkerStore.self) private var store
    @State private var marker: Marker
    @State private var downloading = false

    init(marker: Marker) {
        _marker = State(initialValue: marker)
    }

    private var isReadingThis: Bool {
        drive.phase == .reading && drive.currentMarker?.id == marker.id
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(marker.title)
                    .font(.title.bold())
                if let subtitle = marker.subtitle {
                    Text(subtitle)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                if marker.inscription.isEmpty {
                    if downloading {
                        ProgressView("Getting the inscription from HMdb.org\u{2026}")
                    } else {
                        Text("The inscription couldn't be downloaded. Check the phone's connection.")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text(marker.inscription)
                        .font(.body)
                }
                if let erectedBy = marker.erectedBy {
                    Text("Erected by \(erectedBy)")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                if let link = marker.url, let url = URL(string: link) {
                    Link("View on HMdb.org", destination: url)
                }
                Text("Marker data from The Historical Marker Database, HMdb.org")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if isReadingThis {
                    Button("Stop", systemImage: "stop.fill") { drive.stopReading() }
                } else {
                    Button("Read aloud", systemImage: "speaker.wave.2.fill") { drive.readNow(marker) }
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard marker.inscription.isEmpty, !marker.isDemo else { return }
            downloading = true
            marker = await store.withInscription(marker)
            downloading = false
        }
    }
}
