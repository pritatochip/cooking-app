//
//  RecipeLinkImporter.swift
//  CookingApp
//

import Foundation

/// Problems importing from a link, described in plain language.
nonisolated enum RecipeImportError: LocalizedError, Equatable {
    case invalidLink
    case unreachable
    case pageUnavailable(statusCode: Int)
    case notAWebPage
    case noRecipeFound

    var errorDescription: String? {
        switch self {
        case .invalidLink: "That doesn't look like a web link"
        case .unreachable: "Couldn't reach that page"
        case .pageUnavailable: "That page couldn't be opened"
        case .notAWebPage: "That link isn't a web page"
        case .noRecipeFound: "We couldn't find a recipe on that page"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .invalidLink:
            "Check the link and try again. It should look like www.example.com/recipe."
        case .unreachable:
            "Check your internet connection and try again."
        case .pageUnavailable(let code):
            "The website responded with an error (\(code)). It may be private, moved, or temporarily down."
        case .notAWebPage:
            "Try a link to the recipe's web page instead."
        case .noRecipeFound:
            "Some sites don't share their recipes in a way we can read yet. You can still enter it yourself — we'll keep the link as the source."
        }
    }
}

/// Imports a recipe from a website link.
///
/// Many recipe sites embed a machine-readable copy of each recipe in the page
/// (schema.org "Recipe" data inside `<script type="application/ld+json">` tags).
/// This reads that data and copies only the fields that are actually present.
/// It never fills in a creator, publication, or title that the page didn't state.
nonisolated enum RecipeLinkImporter {

    // MARK: Entry point

    /// Fetches the page and builds a draft. Runs off the main thread.
    @concurrent
    static func importRecipe(from linkText: String) async throws -> ImportDraft {
        guard let url = normalizedURL(from: linkText) else {
            throw RecipeImportError.invalidLink
        }

        var request = URLRequest(url: url, timeoutInterval: 20)
        // Some sites only serve full pages to regular browsers.
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw RecipeImportError.unreachable
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RecipeImportError.pageUnavailable(statusCode: http.statusCode)
        }
        if let mimeType = response.mimeType, !mimeType.contains("html") {
            throw RecipeImportError.notAWebPage
        }

        let html = String(decoding: data, as: UTF8.self)
        return try draft(fromHTML: html, enteredURL: url)
    }

    /// Turns typed text into a web URL, adding "https://" if it was left off.
    /// Returns `nil` for anything that isn't a plausible http(s) link.
    static func normalizedURL(from text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let lowercased = text.lowercased()
        if !lowercased.hasPrefix("http://") && !lowercased.hasPrefix("https://") {
            text = "https://" + text
        }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), host.contains(".") else {
            return nil
        }
        return url
    }

    // MARK: Building the draft

    /// Finds the schema.org Recipe in a page and copies out the fields it actually has.
    static func draft(fromHTML html: String, enteredURL: URL) throws -> ImportDraft {
        let nodes = jsonLDNodes(in: html)
        // Some sites refer to people/organizations elsewhere in the page by "@id".
        var nodesByID: [String: [String: Any]] = [:]
        for node in nodes {
            if let id = node["@id"] as? String, nodesByID[id] == nil {
                nodesByID[id] = node
            }
        }

        guard let recipe = nodes.first(where: { isType($0, "Recipe") }) else {
            throw RecipeImportError.noRecipeFound
        }

        let title = plainText(recipe["name"])
        let ingredients = textList(recipe["recipeIngredient"] ?? recipe["ingredients"])
        let steps = instructionSteps(recipe["recipeInstructions"], nodesByID: nodesByID, depth: 0)

        // A "recipe" with neither ingredients nor steps isn't something we can import.
        guard !ingredients.isEmpty || !steps.isEmpty else {
            throw RecipeImportError.noRecipeFound
        }

        let creator = names(recipe["author"], nodesByID: nodesByID, depth: 0)
        // The publisher named in the recipe data, or the site's own declared name.
        let publication = names(recipe["publisher"], nodesByID: nodesByID, depth: 0)
            ?? metaContent(in: html, property: "og:site_name")
        let sourceURL = canonicalURL(in: html) ?? enteredURL

        var draft = ImportDraft(
            title: title ?? "",
            ingredients: ingredients.joined(separator: "\n"),
            instructions: steps.joined(separator: "\n"),
            sourceType: .website,
            creatorName: creator,
            sourceName: publication,
            originalTitle: title,
            originalURL: sourceURL.absoluteString,
            importMethod: .link,
            imageURL: imageURL(recipe["image"], nodesByID: nodesByID, depth: 0)
        )

        if title == nil {
            draft.warnings.append("The page didn't include the recipe's name. Add a title below.")
        }
        if ingredients.isEmpty {
            draft.warnings.append("No ingredients were found on the page.")
        }
        if steps.isEmpty {
            draft.warnings.append("No instructions were found on the page.")
        }
        return draft
    }

    // MARK: JSON-LD

    /// Every JSON object found in the page's JSON-LD blocks, including nested ones
    /// (e.g. inside "@graph"), in document order.
    static func jsonLDNodes(in html: String) -> [[String: Any]] {
        let blocks = captureGroups(
            #"<script\b[^>]*type\s*=\s*["']?application/ld\+json["']?[^>]*>(.*?)</script>"#,
            in: html
        ).compactMap { $0.first ?? nil }

        var nodes: [[String: Any]] = []
        for block in blocks {
            guard let data = block.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
                continue
            }
            collectObjects(json, into: &nodes, depth: 0)
        }
        return nodes
    }

    private static func collectObjects(_ value: Any, into nodes: inout [[String: Any]], depth: Int) {
        guard depth < 8 else { return }
        if let object = value as? [String: Any] {
            nodes.append(object)
            for child in object.values {
                collectObjects(child, into: &nodes, depth: depth + 1)
            }
        } else if let array = value as? [Any] {
            for child in array {
                collectObjects(child, into: &nodes, depth: depth + 1)
            }
        }
    }

    /// Whether a node's "@type" is the given type (also matches "schema:Recipe",
    /// "https://schema.org/Recipe", and arrays like ["Recipe", "NewsArticle"]).
    static func isType(_ node: [String: Any], _ type: String) -> Bool {
        let types: [String]
        if let single = node["@type"] as? String {
            types = [single]
        } else if let many = node["@type"] as? [String] {
            types = many
        } else {
            return false
        }
        return types.contains { value in
            let last = value.split(whereSeparator: { $0 == "/" || $0 == ":" }).last.map(String.init) ?? value
            return last.caseInsensitiveCompare(type) == .orderedSame
        }
    }

    /// Follows an `{"@id": ...}` reference to the full node, if the page has it.
    private static func resolved(_ value: Any, nodesByID: [String: [String: Any]]) -> Any {
        if let object = value as? [String: Any], object.count == 1, let id = object["@id"] as? String,
           let target = nodesByID[id] {
            return target
        }
        return value
    }

    // MARK: Field extraction

    /// A single line of clean text, or `nil` if empty.
    static func plainText(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let text = decodeEntities(stripTags(string))
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    /// A list of strings (e.g. recipeIngredient), cleaned and with empties removed.
    static func textList(_ value: Any?) -> [String] {
        if let array = value as? [Any] {
            return array.compactMap(plainText)
        }
        if let string = value as? String {
            return multilineText(string)
        }
        return []
    }

    /// Instruction steps from any of the common shapes: a string, a list of strings,
    /// HowToStep objects, or HowToSection objects containing steps.
    static func instructionSteps(_ value: Any?, nodesByID: [String: [String: Any]], depth: Int) -> [String] {
        guard let rawValue = value, depth < 6 else { return [] }
        let node = resolved(rawValue, nodesByID: nodesByID)

        if let string = node as? String {
            return multilineText(string)
        }
        if let array = node as? [Any] {
            return array.flatMap { instructionSteps($0, nodesByID: nodesByID, depth: depth + 1) }
        }
        if let object = node as? [String: Any] {
            // A section (or list) of steps.
            if let items = object["itemListElement"] {
                return instructionSteps(items, nodesByID: nodesByID, depth: depth + 1)
            }
            // A single step: prefer its "text", fall back to its "name".
            if let text = object["text"] as? String {
                return multilineText(text)
            }
            if let name = plainText(object["name"]) {
                return [name]
            }
        }
        return []
    }

    /// Names from an author/publisher value: a string, a Person/Organization object,
    /// a reference, or a list of those. Joined with ", ". `nil` if no name is given.
    static func names(_ value: Any?, nodesByID: [String: [String: Any]], depth: Int) -> String? {
        guard let rawValue = value, depth < 4 else { return nil }
        let node = resolved(rawValue, nodesByID: nodesByID)

        if let string = node as? String {
            return plainText(string)
        }
        if let object = node as? [String: Any] {
            return plainText(object["name"])
        }
        if let array = node as? [Any] {
            var seen: [String] = []
            for item in array {
                if let name = names(item, nodesByID: nodesByID, depth: depth + 1), !seen.contains(name) {
                    seen.append(name)
                }
            }
            return seen.isEmpty ? nil : seen.joined(separator: ", ")
        }
        return nil
    }

    /// The first image URL from a string, ImageObject, reference, or list.
    static func imageURL(_ value: Any?, nodesByID: [String: [String: Any]], depth: Int) -> URL? {
        guard let rawValue = value, depth < 4 else { return nil }
        let node = resolved(rawValue, nodesByID: nodesByID)

        if let string = node as? String {
            return webURL(from: string)
        }
        if let object = node as? [String: Any] {
            return webURL(from: (object["url"] ?? object["contentUrl"]) as? String)
        }
        if let array = node as? [Any] {
            return array.lazy.compactMap { imageURL($0, nodesByID: nodesByID, depth: depth + 1) }.first
        }
        return nil
    }

    private static func webURL(from string: String?) -> URL? {
        guard let string = string?.trimmingCharacters(in: .whitespaces),
              let url = URL(string: string),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
            return nil
        }
        return url
    }

    // MARK: HTML helpers

    /// The page's declared canonical URL, if it's a valid web link.
    static func canonicalURL(in html: String) -> URL? {
        for attributes in tagAttributes(named: "link", in: html)
        where attributes["rel"]?.lowercased().split(separator: " ").contains("canonical") == true {
            if let url = webURL(from: attributes["href"].map(decodeEntities)) {
                return url
            }
        }
        return nil
    }

    /// The `content` of a `<meta property="…">` (or `name="…"`) tag.
    static func metaContent(in html: String, property: String) -> String? {
        for attributes in tagAttributes(named: "meta", in: html)
        where (attributes["property"] ?? attributes["name"])?.lowercased() == property {
            if let content = plainText(attributes["content"]) {
                return content
            }
        }
        return nil
    }

    /// The attributes of every `<name …>` tag in the page, lowercased keys.
    private static func tagAttributes(named name: String, in html: String) -> [[String: String]] {
        let tags = captureGroups("(<\(name)\\b[^>]*>)", in: html).compactMap { $0.first ?? nil }
        return tags.map { tag in
            var attributes: [String: String] = [:]
            for groups in captureGroups(#"([\w:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')"#, in: tag) {
                guard groups.count == 3, let key = groups[0] else { continue }
                attributes[key.lowercased()] = groups[1] ?? groups[2] ?? ""
            }
            return attributes
        }
    }

    /// Text that may contain HTML (e.g. "<p>Step one</p><p>Step two</p>") split into clean lines.
    static func multilineText(_ string: String) -> [String] {
        let withBreaks = string.replacingOccurrences(
            of: #"<\s*(br|/p|/li|/div|/h\d)\s*/?\s*>"#,
            with: "\n",
            options: [.regularExpression, .caseInsensitive]
        )
        return decodeEntities(stripTags(withBreaks))
            .split(whereSeparator: \.isNewline)
            .map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
    }

    static func stripTags(_ string: String) -> String {
        string.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    }

    /// Decodes common HTML entities like "&amp;", "&#39;", and "&#x2F;".
    static func decodeEntities(_ string: String) -> String {
        guard string.contains("&") else { return string }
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
            ("&frac12;", "½"), ("&frac14;", "¼"), ("&frac34;", "¾"), ("&deg;", "°"),
            ("&amp;", "&"),  // last, so "&amp;lt;" becomes "&lt;" rather than "<"
        ]
        for (entity, character) in named {
            result = result.replacingOccurrences(of: entity, with: character)
        }
        return result
    }

    /// For each match of `pattern`, its capture groups (case-insensitive, `.` matches newlines).
    private static func captureGroups(_ pattern: String, in text: String) -> [[String?]] {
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
