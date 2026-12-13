import SwiftUI

@main
struct HistoricMarkersApp: App {
    @State private var settings: AppSettings
    @State private var markers: MarkerStore
    @State private var history: HistoryStore
    @State private var drive: DriveCoordinator

    init() {
        let settings = AppSettings()
        let markers = MarkerStore()
        let history = HistoryStore()
        _settings = State(initialValue: settings)
        _markers = State(initialValue: markers)
        _history = State(initialValue: history)
        _drive = State(initialValue: DriveCoordinator(settings: settings, markers: markers, history: history))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(markers)
                .environment(history)
                .environment(drive)
        }
    }
}
