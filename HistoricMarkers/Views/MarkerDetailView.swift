import SwiftUI

struct MarkerDetailView: View {
    @Environment(DriveCoordinator.self) private var drive
    let marker: Marker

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
                    Text("No inscription text is stored for this marker.")
                        .foregroundStyle(.secondary)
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
    }
}
