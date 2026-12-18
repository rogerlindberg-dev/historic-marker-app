import Foundation
import CoreLocation
import MapKit
import Observation

/// Reading and writing the marker list on disk, off the main thread.
enum MarkerFile {
    static var url: URL {
        URL.applicationSupportDirectory.appending(path: "markers.json")
    }

    static func read() -> [Marker] {
        if let data = try? Data(contentsOf: url),
           let markers = try? JSONDecoder().decode([Marker].self, from: data) {
            return markers
        }
        // Fall back to a list shipped inside the app, if one was added to the project.
        if let bundled = Bundle.main.url(forResource: "markers", withExtension: "json"),
           let data = try? Data(contentsOf: bundled),
           let markers = try? JSONDecoder().decode([Marker].self, from: data) {
            return markers
        }
        return []
    }

    static func write(_ markers: [Marker]) throws {
        try FileManager.default.createDirectory(
            at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(markers)
        try data.write(to: url, options: .atomic)
    }
}

/// All markers loaded on the phone, so the app works without cell signal.
@Observable
@MainActor
final class MarkerStore {
    private(set) var markers: [Marker] = []
    private(set) var isLoading = true
    @ObservationIgnored private var byID: [String: Marker] = [:]
    @ObservationIgnored private var inscriptionFetches: [String: Task<Marker, Never>] = [:]
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init() {
        Task { await load() }
    }

    func load() async {
        isLoading = true
        let loaded = await Task.detached(priority: .userInitiated) { MarkerFile.read() }.value
        setMarkers(loaded)
        isLoading = false
    }

    func marker(id: String) -> Marker? { byID[id] }

    /// Markers inside a square around a point; the alert engine does the exact checks.
    func markers(near location: CLLocation, within meters: CLLocationDistance) -> [Marker] {
        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        let latDelta = meters / 111_000
        let lonDelta = meters / (111_000 * max(cos(lat * .pi / 180), 0.01))
        return markers.filter {
            abs($0.latitude - lat) <= latDelta && abs($0.longitude - lon) <= lonDelta
        }
    }

    /// Markers visible in a map region, capped so the map stays fast.
    func markers(in region: MKCoordinateRegion, limit: Int) -> [Marker] {
        let minLat = region.center.latitude - region.span.latitudeDelta / 2
        let maxLat = region.center.latitude + region.span.latitudeDelta / 2
        let minLon = region.center.longitude - region.span.longitudeDelta / 2
        let maxLon = region.center.longitude + region.span.longitudeDelta / 2
        var result: [Marker] = []
        for m in markers where m.latitude >= minLat && m.latitude <= maxLat
            && m.longitude >= minLon && m.longitude <= maxLon {
            result.append(m)
            if result.count >= limit { break }
        }
        return result
    }

    /// Adds markers from a file chosen in the Files app. Markers with the same id are replaced.
    /// Returns how many markers were in the file.
    func importFile(at url: URL) async throws -> Int {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let ext = url.pathExtension
        let existing = markers
        let (imported, merged) = try await Task.detached(priority: .userInitiated) {
            let imported = try MarkerImporter.markers(from: data, fileExtension: ext)
            var dict = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
            for m in imported { dict[m.id] = m }
            let merged = Array(dict.values)
            try MarkerFile.write(merged)
            return (imported, merged)
        }.value
        setMarkers(merged)
        return imported.count
    }

    // MARK: Inscriptions

    /// Returns the marker with its full inscription, downloading it from HMdb.org the first
    /// time if the imported list didn't include it. Returns the marker unchanged if there is
    /// no signal or HMdb has no text for it. Calling it again while a download is running
    /// waits for that same download.
    func withInscription(_ marker: Marker) async -> Marker {
        let current = byID[marker.id] ?? marker
        guard current.inscription.isEmpty, !current.isDemo,
              InscriptionFetcher.pageURL(for: current) != nil else { return current }
        if let running = inscriptionFetches[current.id] { return await running.value }
        let task = Task<Marker, Never> {
            guard let text = try? await InscriptionFetcher.fetch(for: current) else { return current }
            var updated = current
            updated.inscription = text
            return updated
        }
        inscriptionFetches[current.id] = task
        let updated = await task.value
        inscriptionFetches[current.id] = nil
        if !updated.inscription.isEmpty { save(updated) }
        return updated
    }

    /// Starts downloading the inscription without waiting, so it is ready when needed.
    func prefetchInscription(for marker: Marker) {
        Task { _ = await withInscription(marker) }
    }

    private func save(_ marker: Marker) {
        guard byID[marker.id] != nil, let index = markers.firstIndex(where: { $0.id == marker.id }) else { return }
        markers[index] = marker
        byID[marker.id] = marker
        // Write the file a moment later, so several downloads in a row are saved together.
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, !Task.isCancelled else { return }
            let snapshot = self.markers
            await Task.detached(priority: .utility) { try? MarkerFile.write(snapshot) }.value
        }
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: MarkerFile.url)
        setMarkers([])
    }

    private func setMarkers(_ list: [Marker]) {
        markers = list
        byID = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
    }
}
