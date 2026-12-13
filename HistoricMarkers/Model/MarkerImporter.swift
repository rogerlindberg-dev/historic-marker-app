import Foundation

/// Reads marker lists from CSV (for example a Historical Marker Database
/// download) or from this app's own JSON format.
enum MarkerImporter {
    enum ImportError: LocalizedError {
        case unreadable
        case missingColumns([String])
        case noMarkers

        var errorDescription: String? {
            switch self {
            case .unreadable:
                return "The file couldn't be read as text."
            case .missingColumns(let names):
                return "The file is missing these columns: \(names.joined(separator: ", "))."
            case .noMarkers:
                return "No markers with a title and location were found in the file."
            }
        }
    }

    static func markers(from data: Data, fileExtension: String) throws -> [Marker] {
        if fileExtension.lowercased() == "json" {
            let markers = try JSONDecoder().decode([Marker].self, from: data)
            guard !markers.isEmpty else { throw ImportError.noMarkers }
            return markers
        }
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .isoLatin1) else {
            throw ImportError.unreadable
        }
        return try markers(fromCSV: text)
    }

    static func markers(fromCSV text: String) throws -> [Marker] {
        let rows = parseCSV(text)
        guard let header = rows.first else { throw ImportError.noMarkers }
        let columns = ColumnMap(header: header)

        var missing: [String] = []
        if columns.title == nil { missing.append("Title") }
        if columns.latitude == nil { missing.append("Latitude") }
        if columns.longitude == nil { missing.append("Longitude") }
        guard missing.isEmpty else { throw ImportError.missingColumns(missing) }

        var result: [Marker] = []
        for row in rows.dropFirst() {
            func value(_ index: Int?) -> String? {
                guard let index, index < row.count else { return nil }
                let v = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
                return v.isEmpty ? nil : v
            }
            guard let title = value(columns.title),
                  let lat = value(columns.latitude).flatMap(Double.init),
                  let lon = value(columns.longitude).flatMap(Double.init),
                  (-90...90).contains(lat), (-180...180).contains(lon),
                  !(lat == 0 && lon == 0)
            else { continue }

            let id = value(columns.id).map { "hmdb-\($0)" }
                ?? String(format: "%@|%.5f|%.5f", title, lat, lon)
            result.append(Marker(
                id: id,
                title: title,
                subtitle: value(columns.subtitle),
                inscription: value(columns.inscription) ?? "",
                latitude: lat,
                longitude: lon,
                erectedBy: value(columns.erectedBy),
                url: value(columns.url),
                region: value(columns.region)
            ))
        }
        guard !result.isEmpty else { throw ImportError.noMarkers }
        return result
    }

    /// Finds the columns we need by their header names, whatever their order.
    struct ColumnMap {
        var id: Int?
        var title: Int?
        var subtitle: Int?
        var inscription: Int?
        var latitude: Int?
        var longitude: Int?
        var erectedBy: Int?
        var url: Int?
        var region: Int?

        init(header: [String]) {
            var found: [String: Int] = [:]
            func set(_ key: String, _ index: Int) {
                if found[key] == nil { found[key] = index }
            }
            for (index, raw) in header.enumerated() {
                let name = raw.lowercased().filter { $0.isLetter || $0.isNumber }
                switch name {
                case "markerid", "id", "markerno", "markernumber", "hmdbid":
                    set("id", index)
                case "title", "markertitle", "name":
                    set("title", index)
                case "subtitle":
                    set("subtitle", index)
                case "inscription", "text", "markertext", "description":
                    set("inscription", index)
                case "lat", "latitude":
                    set("latitude", index)
                case "lon", "lng", "long", "longitude":
                    set("longitude", index)
                case "link", "url", "markerurl", "hmdblink", "hmdburl":
                    set("url", index)
                case "state", "stateorprovince", "stateorprov", "region":
                    set("region", index)
                default:
                    if name.hasPrefix("latitude") { set("latitude", index) }
                    else if name.hasPrefix("longitude") { set("longitude", index) }
                    else if name.hasPrefix("inscription") { set("inscription", index) }
                    else if name.hasPrefix("erectedby") { set("erectedBy", index) }
                }
            }
            id = found["id"]
            title = found["title"]
            subtitle = found["subtitle"]
            inscription = found["inscription"]
            latitude = found["latitude"]
            longitude = found["longitude"]
            erectedBy = found["erectedBy"]
            url = found["url"]
            region = found["region"]
        }
    }

    /// A small CSV reader that handles quoted fields, commas and line breaks inside quotes.
    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if inQuotes {
                if c == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else {
                switch c {
                case "\"":
                    inQuotes = true
                case ",":
                    row.append(field)
                    field = ""
                case "\n", "\r\n", "\r":
                    row.append(field)
                    field = ""
                    rows.append(row)
                    row = []
                case "\u{FEFF}":
                    break
                default:
                    field.append(c)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows.filter { !($0.count == 1 && $0[0].isEmpty) }
    }
}
