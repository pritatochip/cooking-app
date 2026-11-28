//
//  RecipeCardHTML.swift
//  CookingApp
//

import Foundation
import os

/// Reads structure from a page's rendered recipe card that its JSON-LD leaves
/// out — ingredient group headings, and the recipe's notes.
///
/// JSON-LD stays the source of every ingredient's wording. The HTML is only
/// used for *where groups begin*, and only when it can be matched to the
/// JSON-LD lines exactly; otherwise the ingredients are left flat. Nothing
/// here looks at a particular site or a particular list of heading words.
nonisolated enum RecipeCardHTML {

    private static let logger = Logger(subsystem: "CookingApp", category: "RecipeImport")

    // MARK: Ingredient groups

    /// Ingredient groups recovered from the page, or `nil` to leave them flat.
    ///
    /// 1. Finds a run of consecutive `<li>` items whose text matches `lines` in
    ///    order (ignoring punctuation, spacing, and markup). Blog prose, comments,
    ///    and nutrition never match, because they aren't these lines.
    /// 2. Where that run moves to a new list, the text directly before the new
    ///    list becomes the group's title — but only if it's the *only* text
    ///    between the lists and sits in a heading-like element (`<h4>`, `<strong>`,
    ///    or a class such as "group-name").
    /// 3. Groups are used only if at least one boundary between lists has a title.
    static func ingredientGroups(in html: String, matching lines: [String]) -> [RecipeTextStructurer.Group]? {
        let keys = lines.map(matchKey)
        guard keys.count >= 2, !keys.contains(where: \.isEmpty) else { return nil }

        let nsHTML = html as NSString
        guard let listItem = try? NSRegularExpression(
            pattern: #"<li\b[^>]*>(.*?)</li>"#, options: [.caseInsensitive, .dotMatchesLineSeparators]
        ) else { return nil }
        let items: [(range: NSRange, key: String, text: String)] = listItem
            .matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
            .map { match in
                let text = HTMLText.line(nsHTML.substring(with: match.range(at: 1))) ?? ""
                return (match.range, matchKey(text), text)
            }
        guard items.count >= keys.count else { return nil }

        // The last matching run: recipe cards come after the article.
        guard let start = stride(from: items.count - keys.count, through: 0, by: -1).first(where: { start in
            keys.indices.allSatisfy { isSameLine(items[start + $0].key, keys[$0]) }
        }) else {
            logger.debug("Recipe card lists didn't match the recipe's ingredients; leaving them flat.")
            return nil
        }
        let run = items[start..<(start + keys.count)].map(\.range)

        // Titles where groups begin: before the first list, and between lists.
        var titles: [Int: String] = [:]
        // Only the markup just before the first item matters for its heading.
        let lookBack = min(run[0].location, 3000)
        let beforeFirst = nsHTML.substring(with: NSRange(location: run[0].location - lookBack, length: lookBack))
        if let title = heading(beforeListIn: beforeFirst, mustBeOnlyText: false) {
            titles[0] = title
        }
        for index in 1..<run.count {
            let gapStart = run[index - 1].location + run[index - 1].length
            let gap = nsHTML.substring(with: NSRange(location: gapStart, length: run[index].location - gapStart))
            guard gap.range(of: #"</(ul|ol)\s*>"#, options: [.regularExpression, .caseInsensitive]) != nil else { continue }
            if let title = heading(beforeListIn: gap, mustBeOnlyText: true) {
                titles[index] = title
            }
        }
        guard titles.keys.contains(where: { $0 > 0 }) else { return nil }

        var groups: [RecipeTextStructurer.Group] = []
        for (index, line) in lines.enumerated() {
            if index == 0 || titles[index] != nil {
                groups.append(RecipeTextStructurer.Group(title: titles[index], lines: []))
            }
            groups[groups.count - 1].lines.append(line)
        }
        logger.debug("Recovered \(groups.count) ingredient groups from the recipe card.")
        return groups
    }

    /// The heading directly before the last `<ul>`/`<ol>` in `html`, if any.
    private static func heading(beforeListIn html: String, mustBeOnlyText: Bool) -> String? {
        // The *last* list opening. (`.backwards` isn't honored for regex searches,
        // so all matches are found and the last one is used.)
        guard let list = html.ranges(of: #/<(?i:ul|ol)\b/#).last else { return nil }
        // Step back over whitespace and closing tags to the last piece of text.
        var before = html[..<list.lowerBound]
        while true {
            before = before.dropLast(while: \.isWhitespace)
            guard before.hasSuffix(">"), let open = before.lastIndex(of: "<"),
                  before[before.index(after: open)...].hasPrefix("/") else { break }
            before = before[..<open]
        }
        // The text must be wrapped in a tag; a list right after other markup has no heading.
        guard let tagStart = before.lastIndex(of: "<") else { return nil }
        let tag = before[tagStart...].prefix { $0 != ">" }
        let rawText = before[before.index(after: before[tagStart...].firstIndex(of: ">") ?? tagStart)...]
        guard let text = HTMLText.line(String(rawText)), isHeadingTag(String(tag)) else { return nil }

        if mustBeOnlyText {
            let allText = HTMLText.line(HTMLText.stripTags(html)) ?? ""
            guard allText == text else { return nil }
        }

        let title = text.trimmingCharacters(in: CharacterSet(charactersIn: ":").union(.whitespaces))
        guard !title.isEmpty, title.count <= 60, title.split(separator: " ").count <= 8,
              title.contains(where: \.isLetter), !".!?".contains(title.last ?? " "),
              // The card's own "Ingredients" header isn't a group.
              RecipeTextParser.heading(in: title) == nil
        else { return nil }
        return title
    }

    /// `<h4 …>`, `<strong>`, `<b>`, or any tag whose class says it's a heading.
    private static func isHeadingTag(_ tag: String) -> Bool {
        let lower = tag.lowercased()
        let name = lower.dropFirst().prefix { $0.isLetter || $0.isNumber }
        if ["h1", "h2", "h3", "h4", "h5", "h6", "strong", "b"].contains(String(name)) {
            return true
        }
        guard let classRange = lower.range(of: #"class\s*=\s*["'][^"']*["']"#, options: .regularExpression) else {
            return false
        }
        let classes = lower[classRange]
        return ["group", "heading", "header", "title", "name", "subhead"].contains { classes.contains($0) }
    }

    /// A comparable form of an ingredient line: lowercase letters and digits only,
    /// with fraction characters as digits ("½" → "12", like "1/2").
    static func matchKey(_ text: String) -> String {
        let fractions: [Character: String] = [
            "½": "12", "⅓": "13", "⅔": "23", "¼": "14", "¾": "34", "⅛": "18", "⅜": "38", "⅝": "58", "⅞": "78",
        ]
        var key = ""
        for character in HTMLText.decodeEntities(text).lowercased() {
            if let digits = fractions[character] {
                key += digits
            } else if character.isLetter || character.isNumber {
                key.append(character)
            }
        }
        return key
    }

    /// Equal, or nearly so (one is a slightly longer version of the other).
    private static func isSameLine(_ a: String, _ b: String) -> Bool {
        guard !a.isEmpty, !b.isEmpty else { return false }
        if a == b { return true }
        let (short, long) = a.count < b.count ? (a, b) : (b, a)
        return long.hasPrefix(short) && Double(short.count) / Double(long.count) >= 0.85
    }

    // MARK: Notes

    /// The recipe card's notes, e.g. `<div class="…-recipe-notes">` or
    /// `"…-recipes-notes-body"`, as plain lines. Only that one element is read —
    /// never the article, comments, or nutrition.
    static func notes(in html: String) -> String? {
        guard let opening = try? NSRegularExpression(
            pattern: #"<(div|section)\b[^>]*class\s*=\s*["'][^"']*?([\w-]*recipes?-notes(?:-body|-container)?)\b[^"']*["'][^>]*>"#,
            options: [.caseInsensitive]
        ) else { return nil }
        let nsHTML = html as NSString
        let matches = opening.matches(in: html, range: NSRange(location: 0, length: nsHTML.length))
        // The innermost body if the card has one, else the notes container.
        guard let match = matches.first(where: { nsHTML.substring(with: $0.range(at: 2)).hasSuffix("-body") }) ?? matches.first
        else { return nil }

        let tagName = nsHTML.substring(with: match.range(at: 1)).lowercased()
        guard let inner = balancedContent(of: tagName, in: html, after: match.range.location + match.range.length) else {
            return nil
        }
        var lines = HTMLText.lines(inner)
        // Drop the card's own "Notes" header.
        if let first = lines.first, let (kind, rest) = RecipeTextParser.heading(in: first),
           kind == .notes, rest == nil {
            lines.removeFirst()
        }
        let text = lines.joined(separator: "\n")
        // Unusually long "notes" means the wrong element was found.
        guard !text.isEmpty, text.count <= 5000 else { return nil }
        return text
    }

    /// The HTML inside an element whose opening tag ends at `offset`, up to its
    /// matching close tag (nested tags of the same name are counted).
    private static func balancedContent(of tagName: String, in html: String, after offset: Int) -> String? {
        let nsHTML = html as NSString
        guard let tags = try? NSRegularExpression(pattern: "<(/?)\(tagName)\\b[^>]*>", options: [.caseInsensitive]) else {
            return nil
        }
        var depth = 1
        let searchRange = NSRange(location: offset, length: nsHTML.length - offset)
        for match in tags.matches(in: html, range: searchRange) {
            depth += nsHTML.substring(with: match.range(at: 1)).isEmpty ? 1 : -1
            if depth == 0 {
                return nsHTML.substring(with: NSRange(location: offset, length: match.range.location - offset))
            }
        }
        return nil
    }
}

private extension Substring {
    nonisolated func dropLast(while predicate: (Character) -> Bool) -> Substring {
        var result = self
        while let last = result.last, predicate(last) { result = result.dropLast() }
        return result
    }
}
