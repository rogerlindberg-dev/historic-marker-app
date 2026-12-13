import SwiftUI

/// The main screen in the dash mount: big text, big buttons, nothing to read while moving.
struct DriveView: View {
    @Environment(DriveCoordinator.self) private var drive
    @Environment(MarkerStore.self) private var store

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if !store.isLoading && store.markers.isEmpty {
                    noMarkersBanner
                }
                if drive.locationDenied {
                    Label("Location is turned off for Road Markers. Turn it on in the Settings app.",
                          systemImage: "location.slash")
                        .font(.callout)
                        .foregroundStyle(.red)
                }
                statusCard
                Spacer()
                controls
            }
            .padding()
            .navigationTitle("Drive")
        }
    }

    // MARK: Status

    @ViewBuilder
    private var statusCard: some View {
        VStack(spacing: 12) {
            switch drive.phase {
            case .notDriving:
                Image(systemName: "signpost.right")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                Text("Ready when you are")
                    .font(.title.bold())
                Text("\(store.markers.count.formatted()) markers loaded")
                    .foregroundStyle(.secondary)
            case .watching:
                Text("\(Geo.mph(drive.lastLocation?.speed ?? 0)) mph")
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Text("Watching \(Geo.shortDistance(drive.alertDistance)) ahead for markers")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            case .asking, .listening:
                markerHeader
                Text(drive.phase == .listening ? "Say \u{201C}yes\u{201D} or \u{201C}no\u{201D}" : "Asking\u{2026}")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            case .reading:
                markerHeader
                Label("Reading aloud", systemImage: "speaker.wave.3.fill")
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 24))
    }

    @ViewBuilder
    private var markerHeader: some View {
        if let marker = drive.currentMarker {
            Text(marker.title)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .lineLimit(4)
                .minimumScaleFactor(0.6)
            if let distance = drive.currentDistance {
                Text(Geo.shortDistance(distance) + " ahead")
                    .font(.title3)
            }
        }
    }

    // MARK: Buttons

    @ViewBuilder
    private var controls: some View {
        switch drive.phase {
        case .asking, .listening:
            HStack(spacing: 16) {
                bigButton("No", systemImage: "xmark", color: .gray) { drive.answer(.no) }
                bigButton("Yes", systemImage: "checkmark", color: .green) { drive.answer(.yes) }
            }
        case .reading:
            bigButton("Stop", systemImage: "stop.fill", color: .red) { drive.stopReading() }
        case .watching:
            bigButton("End Drive", systemImage: "flag.checkered", color: .orange) { drive.endDrive() }
        case .notDriving:
            VStack(spacing: 12) {
                bigButton("Start Drive", systemImage: "car.fill", color: .accentColor) {
                    Task { await drive.startDrive() }
                }
                Button("Test the voice prompt") { drive.testPrompt() }
                    .font(.headline)
            }
        }
    }

    private func bigButton(_ title: String, systemImage: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.title.bold())
                .frame(maxWidth: .infinity, minHeight: 110)
        }
        .buttonStyle(.borderedProminent)
        .tint(color)
        .clipShape(RoundedRectangle(cornerRadius: 24))
    }

    private var noMarkersBanner: some View {
        Label("No markers loaded yet. Import a marker list in Settings.", systemImage: "tray")
            .font(.callout)
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.yellow.opacity(0.25), in: RoundedRectangle(cornerRadius: 12))
    }
}
