import Foundation
import CoreLocation

/// Decides which marker, if any, to offer next. Pure logic, no side effects.
struct AlertEngine {
    /// Ask this many seconds before reaching the marker.
    var leadTime: TimeInterval = 60
    /// Never ask closer than this (about a quarter mile), so there is time to answer in slow traffic.
    var minimumDistance: CLLocationDistance = 400
    /// Never look further than this (about 2 miles).
    var maximumDistance: CLLocationDistance = 3_200
    /// A marker counts as "ahead" if it is within this angle of the direction of travel...
    var headingTolerance: CLLocationDegrees = 35
    /// ...or within this distance of the line straight ahead.
    var maximumSideOffset: CLLocationDistance = 250

    /// About 1 mile at 60 mph, half a mile at 30 mph.
    func alertDistance(speed: CLLocationSpeed) -> CLLocationDistance {
        let metersPerSecond = max(speed, 0)
        return min(max(metersPerSecond * leadTime, minimumDistance), maximumDistance)
    }

    /// The closest marker ahead that is within the alert distance and not excluded.
    /// - Parameter course: direction of travel in degrees, or nil if stopped or unknown.
    func nextMarker(
        from location: CLLocation,
        speed: CLLocationSpeed,
        course: CLLocationDirection?,
        candidates: [Marker],
        excluding excluded: Set<String>
    ) -> (marker: Marker, distance: CLLocationDistance)? {
        let reach = alertDistance(speed: speed)
        var best: (marker: Marker, distance: CLLocationDistance)?
        for marker in candidates where !excluded.contains(marker.id) {
            let distance = location.distance(from: marker.location)
            guard distance <= reach else { continue }
            if let course {
                let bearing = Geo.bearing(from: location.coordinate, to: marker.coordinate)
                let angle = Geo.angleBetween(bearing, course)
                guard angle < 90 else { continue } // behind us
                let sideOffset = distance * sin(angle * .pi / 180)
                guard angle <= headingTolerance || sideOffset <= maximumSideOffset else { continue }
            }
            if best == nil || distance < best!.distance {
                best = (marker, distance)
            }
        }
        return best
    }
}

enum Geo {
    static let metersPerMile = 1_609.344

    /// Compass bearing in degrees (0 = north) from one point to another.
    static func bearing(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> CLLocationDirection {
        let lat1 = a.latitude * .pi / 180
        let lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let degrees = atan2(y, x) * 180 / .pi
        return (degrees + 360).truncatingRemainder(dividingBy: 360)
    }

    /// The smaller angle between two compass directions, 0 to 180.
    static func angleBetween(_ a: CLLocationDirection, _ b: CLLocationDirection) -> CLLocationDirection {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return d > 180 ? 360 - d : d
    }

    /// "about half a mile", "about 1 mile", "just ahead".
    static func spokenDistance(_ meters: CLLocationDistance) -> String {
        let miles = meters / metersPerMile
        if miles < 0.15 { return "just ahead" }
        let quarters = (miles * 4).rounded()
        switch quarters {
        case ...1: return "about a quarter mile ahead"
        case 2: return "about half a mile ahead"
        case 3: return "about three quarters of a mile ahead"
        case 4: return "about 1 mile ahead"
        default:
            let rounded = (miles * 2).rounded() / 2
            let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(format: "%.1f", rounded)
            return "about \(text) miles ahead"
        }
    }

    /// "0.5 mi" for the screen.
    static func shortDistance(_ meters: CLLocationDistance) -> String {
        String(format: "%.1f mi", meters / metersPerMile)
    }

    static func mph(_ metersPerSecond: CLLocationSpeed) -> Int {
        Int((max(metersPerSecond, 0) * 2.23694).rounded())
    }
}
