//
//  HTMLText.swift
//  CookingApp
//

import Foundation

/// Cleans text taken from web pages: decodes HTML entities, removes tags,
/// and tidies whitespace — without rewording anything. Fractions, units,
/// and punctuation are kept exactly as written.
nonisolated enum HTMLText {

    /// A single line of clean text, or `nil` if nothing is left.
    /// e.g. "Grandma&#39;s  <b>Best</b> Pie" → "Grandma's Best Pie"
    static func line(_ string: String) -> String? {
        let text = decodeEntities(stripTags(string))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    /// Text that may contain HTML line structure (paragraphs, line breaks,
    /// list items) split into clean, non-empty lines.
    /// e.g. "<p>Step one</p><p>Step two</p>" → ["Step one", "Step two"]
    static func lines(_ string: String) -> [String] {
        let withBreaks = string.replacingOccurrences(
            of: #"<\s*(br|/p|/li|/div|/h\d)\s*/?\s*>"#,
            with: "\n",
            options: [.regularExpression, .caseInsensitive]
        )
        return decodeEntities(stripTags(withBreaks))
            .components(separatedBy: .newlines)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
    }

    static func stripTags(_ string: String) -> String {
        string.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }

    /// Decodes HTML entities like "&amp;", "&#39;", "&#x2F;", and "&frac12;".
    /// Runs twice so double-encoded text ("&amp;#39;", common on blogs) also decodes.
    static func decodeEntities(_ string: String) -> String {
        var result = string
        for _ in 0..<2 where result.contains("&") {
            result = decodeEntitiesOnce(result)
        }
        return result
    }

    private static func decodeEntitiesOnce(_ string: String) -> String {
        var result = string

        // Numeric entities: &#39; and &#x27;
        for groups in captureGroups(#"&#([xX]?)([0-9a-fA-F]+);"#, in: result).reversed() {
            guard groups.count == 2, let digits = groups[1] else { continue }
            let isHex = groups[0]?.isEmpty == false
            if let value = UInt32(digits, radix: isHex ? 16 : 10), let scalar = Unicode.Scalar(value) {
                result = result.replacingOccurrences(
                    of: "&#\(groups[0] ?? "")\(digits);",
                    with: String(Character(scalar))
                )
            }
        }

        let named: [(String, String)] = [
            ("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">"),
            ("&nbsp;", " "), ("&ndash;", "–"), ("&mdash;", "—"), ("&hellip;", "…"),
            ("&rsquo;", "’"), ("&lsquo;", "‘"), ("&rdquo;", "”"), ("&ldquo;", "“"),
            ("&frac12;", "½"), ("&frac14;", "¼"), ("&frac34;", "¾"), ("&frac13;", "⅓"),
            ("&frac23;", "⅔"), ("&frac18;", "⅛"), ("&deg;", "°"), ("&times;", "×"),
            ("&eacute;", "é"), ("&egrave;", "è"), ("&ntilde;", "ñ"), ("&ccedil;", "ç"),
            ("&uuml;", "ü"), ("&ouml;", "ö"), ("&auml;", "ä"), ("&bull;", "•"),
            ("&reg;", "®"), ("&trade;", "™"), ("&copy;", "©"),
            ("&amp;", "&"),  // last, so "&amp;lt;" becomes "&lt;" rather than "<"
        ]
        for (entity, character) in named {
            result = result.replacingOccurrences(of: entity, with: character)
        }
        return result
    }

    /// For each match of `pattern`, its capture groups (case-insensitive, `.` matches newlines).
    static func captureGroups(_ pattern: String, in text: String) -> [[String?]] {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else { return [] }
        let nsText = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: nsText.length)).map { match in
            (1..<max(match.numberOfRanges, 1)).map { index in
                let range = match.range(at: index)
                return range.location == NSNotFound ? nil : nsText.substring(with: range)
            }
        }
    }
}

/// Facts about a web page that don't depend on recipe data: its canonical
/// link, site name, and title. Only declared metadata is used — never body text.
nonisolated struct HTMLPageMetadata: Equatable, Sendable {
    var canonicalURL: URL?
    /// From `<meta property="og:site_name">`.
    var siteName: String?
    /// From `og:title`, falling back to `<title>`.
    var title: String?

    init(html: String) {
        canonicalURL = Self.canonicalURL(in: html)
        siteName = Self.metaContent(in: html, property: "og:site_name")
        title = Self.metaContent(in: html, property: "og:title")
            ?? HTMLText.captureGroups(#"<title\b[^>]*>(.*?)</title>"#, in: html)
                .first?.first?.flatMap(HTMLText.line)
    }

    private static func canonicalURL(in html: String) -> URL? {
        for attributes in tagAttributes(named: "link", in: html)
        where attributes["rel"]?.lowercased().split(separator: " ").contains("canonical") == true {
            if let url = webURL(attributes["href"].map(HTMLText.decodeEntities)) {
                return url
            }
        }
        return nil
    }

    /// The `content` of a `<meta property="…">` (or `name="…"`) tag.
    private static func metaContent(in html: String, property: String) -> String? {
        for attributes in tagAttributes(named: "meta", in: html)
        where (attributes["property"] ?? attributes["name"])?.lowercased() == property {
            if let content = attributes["content"].flatMap(HTMLText.line) {
                return content
            }
        }
        return nil
    }

    /// The attributes of every `<name …>` tag in the page, with lowercased keys.
    private static func tagAttributes(named name: String, in html: String) -> [[String: String]] {
        let tags = HTMLText.captureGroups("(<\(name)\\b[^>]*>)", in: html).compactMap { $0.first ?? nil }
        return tags.map { tag in
            var attributes: [String: String] = [:]
            for groups in HTMLText.captureGroups(#"([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')"#, in: tag) {
                guard groups.count == 3, let key = groups[0] else { continue }
                attributes[key.lowercased()] = groups[1] ?? groups[2] ?? ""
            }
            return attributes
        }
    }

    /// An http(s) URL from a string, or `nil`.
    static func webURL(_ string: String?) -> URL? {
        guard let string = string?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: string),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
            return nil
        }
        return url
    }
}
