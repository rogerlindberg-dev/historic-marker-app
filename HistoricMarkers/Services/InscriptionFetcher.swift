import Foundation

/// Gets a marker's full inscription from its page on HMdb.org.
///
/// HMdb's state download files have titles and locations but no inscriptions, so the
/// app fetches the one page for a marker when it is about to be read, the same as
/// opening that page in Safari. The text is then saved on the phone and never fetched again.
enum InscriptionFetcher {
    enum FetchError: Error { case noPage, noInscription }

    /// The marker's HMdb page, from its link or its HMdb number.
    static func pageURL(for marker: Marker) -> URL? {
        if let link = marker.url, let url = URL(string: link), url.host?.contains("hmdb.org") == true {
            return url
        }
        if marker.id.hasPrefix("hmdb-") {
            let number = marker.id.dropFirst("hmdb-".count)
            if !number.isEmpty, number.allSatisfy(\.isNumber) {
                return URL(string: "https://www.hmdb.org/m.asp?m=\(number)")
            }
        }
        return nil
    }

    /// Downloads and returns the inscription text, without the title in front.
    static func fetch(for marker: Marker) async throws -> String {
        guard let url = pageURL(for: marker) else { throw FetchError.noPage }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Road Markers (personal iPhone app)", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        let html = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .windowsCP1252) ?? ""
        let text = inscription(fromPage: html, title: marker.title, subtitle: marker.subtitle)
        guard !text.isEmpty else { throw FetchError.noInscription }
        return text
    }

    /// HMdb puts a read-aloud copy of each inscription in `<div id=inscription1>`
    /// (and inscription2, 3... for markers with more than one side).
    static func inscription(fromPage html: String, title: String, subtitle: String?) -> String {
        let pattern = #"<div[^>]*\bid\s*=\s*['"]?inscription\d+['"]?[^>]*>(.*?)</div>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return ""
        }
        let range = NSRange(html.startIndex..., in: html)
        let sides = regex.matches(in: html, range: range).compactMap { match -> String? in
            guard let r = Range(match.range(at: 1), in: html) else { return nil }
            var side = clean(String(html[r]))
            for lead in [title, subtitle ?? ""] where !lead.isEmpty {
                side = dropLeading(lead, from: side)
            }
            return side.isEmpty ? nil : side
        }
        return sides.joined(separator: "\n\n")
    }

    /// Turns the HTML snippet into plain sentences.
    static func clean(_ snippet: String) -> String {
        var s = snippet
            .replacingOccurrences(of: #"<br\s*/?>"#, with: " ", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        s = decodeEntities(s)
        s = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        // HMdb joins the parts with " , ", which reads aloud as an odd pause.
        s = s.replacingOccurrences(of: #"\s*([.!?])\s*,\s+"#, with: "$1 ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+,\s+"#, with: ". ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\s+([.,;:])"#, with: "$1", options: .regularExpression)
        return s.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",")))
    }

    private static func dropLeading(_ lead: String, from text: String) -> String {
        let trimmedLead = lead.trimmingCharacters(in: .whitespaces)
        guard text.lowercased().hasPrefix(trimmedLead.lowercased()) else { return text }
        var rest = text.dropFirst(trimmedLead.count)
        while let first = rest.first, ".,:;- ".contains(first) { rest = rest.dropFirst() }
        return String(rest)
    }

    private static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        let named: [String: String] = [
            "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
            "rsquo": "\u{2019}", "lsquo": "\u{2018}", "rdquo": "\u{201D}", "ldquo": "\u{201C}",
            "mdash": "\u{2014}", "ndash": "\u{2013}", "hellip": "\u{2026}",
        ]
        var result = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            result += rest[..<amp]
            let after = rest[rest.index(after: amp)...]
            if let semi = after.prefix(10).firstIndex(of: ";") {
                let name = String(after[..<semi])
                var replacement: String?
                if name.hasPrefix("#x") || name.hasPrefix("#X") {
                    replacement = UInt32(name.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else if name.hasPrefix("#") {
                    replacement = UInt32(name.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
                } else {
                    replacement = named[name.lowercased()]
                }
                if let replacement {
                    result += replacement
                    rest = after[after.index(after: semi)...]
                    continue
                }
            }
            result += "&"
            rest = after
        }
        result += rest
        return result
    }
}
