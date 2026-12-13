import Foundation
import Observation

struct HeardMarker: Identifiable, Codable, Hashable {
    var id = UUID()
    let markerID: String
    let title: String
    let date: Date
}

/// Markers that have been read aloud, newest last.
@Observable
@MainActor
final class HistoryStore {
    private(set) var entries: [HeardMarker] = []
    private(set) var heardIDs: Set<String> = []

    private static var url: URL {
        URL.applicationSupportDirectory.appending(path: "history.json")
    }

    init() {
        if let data = try? Data(contentsOf: Self.url),
           let saved = try? JSONDecoder().decode([HeardMarker].self, from: data) {
            entries = saved
            heardIDs = Set(saved.map(\.markerID))
        }
    }

    func record(_ marker: Marker) {
        guard !marker.isDemo else { return }
        entries.append(HeardMarker(markerID: marker.id, title: marker.title, date: .now))
        heardIDs.insert(marker.id)
        save()
    }

    func clear() {
        entries = []
        heardIDs = []
        save()
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: Self.url, options: .atomic)
        } catch {
            print("Could not save history: \(error)")
        }
    }
}
