import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            DriveView()
                .tabItem { Label("Drive", systemImage: "car.fill") }
            MarkerMapView()
                .tabItem { Label("Map", systemImage: "map.fill") }
            HistoryView()
                .tabItem { Label("Heard", systemImage: "clock.fill") }
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
    }
}
