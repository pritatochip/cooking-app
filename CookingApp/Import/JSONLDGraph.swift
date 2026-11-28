//
//  JSONLDGraph.swift
//  CookingApp
//

import Foundation

/// Every structured-data object found in a page's JSON-LD blocks.
///
/// Pages usually have several blocks — WebPage, Organization, Person,
/// BreadcrumbList, Article, Recipe — in any order, as single objects, arrays,
/// or `@graph` collections, nested to any depth. This finds *every* object in
/// *every* block, so callers can search for the one they need instead of
/// assuming the first block is the recipe.
///
/// Each block is parsed on its own: a malformed block is skipped (after one
/// repair attempt) and the rest are still read.
nonisolated struct JSONLDGraph {
    /// Every JSON object, in document order, including nested ones.
    let nodes: [[String: Any]]
    /// Nodes that declare an "@id", for following `{"@id": …}` references.
    let nodesByID: [String: [String: Any]]
    /// How many blocks were found, and how many couldn't be read.
    let blockCount: Int
    let unreadableBlockCount: Int

    init(html: String) {
        let blocks = Self.scriptBlocks(in: html)
        var nodes: [[String: Any]] = []
        var unreadable = 0
        for block in blocks {
            if let json = Self.parse(block) {
                Self.collectObjects(json, into: &nodes, depth: 0)
            } else {
                unreadable += 1
            }
        }

        var byID: [String: [String: Any]] = [:]
        for node in nodes {
            // Keep the fullest version of a node if it's declared more than once.
            if let id = node["@id"] as? String, (byID[id]?.count ?? 0) < node.count {
                byID[id] = node
            }
        }
        self.nodes = nodes
        self.nodesByID = byID
        self.blockCount = blocks.count
        self.unreadableBlockCount = unreadable
    }

    // MARK: Finding and reading blocks

    /// The contents of every `<script type="application/ld+json">` tag.
    static func scriptBlocks(in html: String) -> [String] {
        HTMLText.captureGroups(
            #"<script\b[^>]*type\s*=\s*["']?application/ld\+json["']?[^>]*>(.*?)</script>"#,
            in: html
        ).compactMap { $0.first ?? nil }
    }

    /// Parses one block. Some sites wrap JSON-LD in HTML comments or CDATA,
    /// or leave raw line breaks inside strings (invalid JSON); those are
    /// repaired once before giving up on the block.
    static func parse(_ block: String) -> Any? {
        let trimmed = block.trimmingCharacters(in: .whitespacesAndNewlines)
        if let json = decode(trimmed) {
            return json
        }
        var repaired = trimmed
        for wrapper in ["<!--", "-->", "//<![CDATA[", "//]]>", "<![CDATA[", "]]>"] {
            repaired = repaired.replacingOccurrences(of: wrapper, with: "")
        }
        // Raw line breaks and tabs are only invalid inside strings; as spaces
        // they're harmless everywhere.
        repaired = repaired.components(separatedBy: .controlCharacters).joined(separator: " ")
        repaired = repaired.trimmingCharacters(in: .whitespacesAndNewlines)
        while repaired.hasSuffix(";") { repaired.removeLast() }
        return decode(repaired)
    }

    private static func decode(_ text: String) -> Any? {
        guard let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    private static func collectObjects(_ value: Any, into nodes: inout [[String: Any]], depth: Int) {
        guard depth < 12 else { return }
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

    // MARK: Reading nodes

    /// Every node of the given type, in document order.
    func nodes(ofType type: String) -> [[String: Any]] {
        nodes.filter { Self.isType($0, type) }
    }

    /// Follows an `{"@id": …}` reference to the full node, if the page has it.
    func resolve(_ value: Any) -> Any {
        if let object = value as? [String: Any], let id = object["@id"] as? String,
           object.count <= 2, let target = nodesByID[id] {
            return target
        }
        return value
    }

    /// Whether a node's type is `type`. Accepts "@type" or "type", a single
    /// string or an array (["Recipe", "NewsArticle"]), and prefixed forms
    /// like "schema:Recipe" or "https://schema.org/Recipe".
    static func isType(_ node: [String: Any], _ type: String) -> Bool {
        types(of: node).contains { $0.caseInsensitiveCompare(type) == .orderedSame }
    }

    /// A node's types with any "schema:" / URL prefix removed.
    static func types(of node: [String: Any]) -> [String] {
        let raw = node["@type"] ?? node["type"]
        let values: [String]
        if let single = raw as? String {
            values = [single]
        } else if let many = raw as? [Any] {
            values = many.compactMap { $0 as? String }
        } else {
            values = []
        }
        return values.map { value in
            value.split(whereSeparator: { $0 == "/" || $0 == ":" || $0 == "#" }).last.map(String.init) ?? value
        }
    }
}
