import SwiftUI
import MapKit

struct MarkerMapView: View {
    @Environment(MarkerStore.self) private var store

    @State private var position: MapCameraPosition = .userLocation(
        fallback: .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 38.9, longitude: -77.03),
            span: MKCoordinateSpan(latitudeDelta: 1.0, longitudeDelta: 1.0))))
    @State private var region: MKCoordinateRegion?
    @State private var visible: [Marker] = []
    @State private var selected: Marker?

    private let maxPins = 300

    var body: some View {
        NavigationStack {
            Map(position: $position) {
                UserAnnotation()
                ForEach(visible) { marker in
                    Annotation(marker.title, coordinate: marker.coordinate) {
                        Button {
                            selected = marker
                        } label: {
                            Image(systemName: "signpost.right.fill")
                                .font(.caption)
                                .padding(6)
                                .background(Color.accentColor, in: Circle())
                                .foregroundStyle(.white)
                        }
                    }
                    .annotationTitles(.hidden)
                }
            }
            .mapControls {
                MapUserLocationButton()
                MapCompass()
                MapScaleView()
            }
            .onMapCameraChange(frequency: .onEnd) { context in
                region = context.region
                refresh()
            }
            .onChange(of: store.markers.count) { refresh() }
            .overlay(alignment: .top) {
                if let region, region.span.latitudeDelta > 0.6 {
                    Text("Zoom in to see all markers")
                        .font(.footnote)
                        .padding(8)
                        .background(.thinMaterial, in: Capsule())
                        .padding(.top, 8)
                }
            }
            .sheet(item: $selected) { marker in
                NavigationStack { MarkerDetailView(marker: marker) }
                    .presentationDetents([.medium, .large])
            }
            .navigationTitle("Map")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func refresh() {
        guard let region else { return }
        visible = store.markers(in: region, limit: maxPins)
    }
}
