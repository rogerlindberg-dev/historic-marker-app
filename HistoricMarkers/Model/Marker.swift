import Foundation
import CoreLocation

/// One historic marker: where it stands and what it says.
struct Marker: Identifiable, Codable, Hashable, Sendable {
    let id: String
    var title: String
    var subtitle: String?
    var inscription: String
    var latitude: Double
    var longitude: Double
    var erectedBy: String?
    var url: String?
    var region: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var location: CLLocation {
        CLLocation(latitude: latitude, longitude: longitude)
    }

    /// The text spoken when the driver says yes.
    var readAloudText: String {
        var parts = [title]
        if let subtitle, !subtitle.isEmpty { parts.append(subtitle) }
        if !inscription.isEmpty { parts.append(inscription) }
        if let erectedBy, !erectedBy.isEmpty { parts.append("Erected by \(erectedBy).") }
        return parts
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .map { $0.hasSuffix(".") || $0.hasSuffix("!") || $0.hasSuffix("?") ? $0 : $0 + "." }
            .joined(separator: " ")
    }

    var isDemo: Bool { id.hasPrefix("demo-") }

    /// A clearly labelled practice marker, placed just ahead of the given spot,
    /// used by the "Test the voice prompt" button.
    static func demo(near location: CLLocation?) -> Marker {
        let base = location?.coordinate ?? CLLocationCoordinate2D(latitude: 38.8977, longitude: -77.0365)
        return Marker(
            id: "demo-\(UUID().uuidString)",
            title: "Test marker",
            subtitle: nil,
            inscription: "This is a test of the read aloud feature. When you are driving, the real marker's inscription will be read here.",
            latitude: base.latitude + 0.005,
            longitude: base.longitude,
            erectedBy: nil,
            url: nil,
            region: nil
        )
    }
}
