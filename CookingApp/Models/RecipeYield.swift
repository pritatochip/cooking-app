//
//  RecipeYield.swift
//  CookingApp
//

import Foundation

/// The single place that turns stored yield values into display text, so
/// every screen shows a yield the same way.
///
/// - Servings, or a plain number with no unit → "Serves 4", "Serves 1"
/// - Items → "Makes 12 cookies", "Makes 1 loaf"
/// - Original text in either form ("4 servings", "24 cookies") reads the same way
/// - Other original text → that text, tidied ("Makes one 9-inch pie")
///
/// Presentation only: stored values are never changed here.
nonisolated enum RecipeYield {
    /// A yield split into a quiet label and its value, e.g. "Makes" + "18 cookies".
    struct Display: Equatable, Sendable {
        /// e.g. "Serves", "Makes", or "Yield". `nil` when the value already
        /// reads as a full phrase ("Makes one 9-inch pie").
        var label: String?
        var value: String

        /// The whole phrase, e.g. "Makes 18 cookies".
        var text: String {
            label.map { "\($0) \(value)" } ?? value
        }
    }

    /// Units that explicitly mean "this many people".
    static let servingUnits: Set<String> = [
        "serving", "servings", "person", "people", "portion", "portions",
    ]

    /// Whether a yield with this unit counts servings. A plain number with no
    /// unit ("Yield: 4") is read as servings, as recipes conventionally mean.
    static func isServings(_ unit: String?) -> Bool {
        guard let unit = unit?.trimmingCharacters(in: .whitespaces), !unit.isEmpty else { return true }
        return servingUnits.contains(unit.lowercased())
    }

    /// What original yield text says, when it's a simple count.
    enum Interpretation: Equatable, Sendable {
        /// "4", "4 servings", "Serves 4–6", "Servings: 4"
        case servings(amount: Double, upper: Double?)
        /// "24 cookies", "Makes 2 loaves", "Yield: 1 loaf"
        case items(amount: Double, upper: Double?, unit: String)
    }

    /// Reads simple yield text: an optional leading word ("Serves", "Makes",
    /// "Yield", with or without a colon), then a number or range, then an
    /// optional unit. Returns `nil` for anything else ("Makes one 9-inch pie").
    static func interpret(_ text: String) -> Interpretation? {
        var rest = tidy(text)
        var saysServes = false
        var saysMakes = false

        let leadingWords = ["servings", "serves", "feeds", "yields", "yield", "makes"]
        let lower = rest.lowercased()
        if let word = leadingWords.first(where: { lower.hasPrefix($0 + ":") || lower.hasPrefix($0 + " ") }) {
            saysServes = ["servings", "serves", "feeds"].contains(word)
            saysMakes = word == "makes"
            rest = String(rest.dropFirst(word.count))
                .trimmingCharacters(in: CharacterSet(charactersIn: ": "))
        }

        // A number or range at the start, then whatever is left as the unit.
        guard let match = rest.firstMatch(of: #/^(\d+(?:[.,]\d+)?(?:\s*(?:-|–|—|to)\s*\d+(?:[.,]\d+)?)?)\s*(.*)$/#),
              let amount = parseAmount(String(match.output.1)) else {
            return nil
        }
        let unit = String(match.output.2).trimmingCharacters(in: .whitespaces)

        // "Makes 4" doesn't say 4 of what, so it isn't read as servings; it's shown as written.
        if saysMakes && unit.isEmpty { return nil }
        // "6 servings (2 cups each)" or "12; 2 loaves" say more than one amount
        // and unit can hold, so they're kept as written instead.
        if unit.contains(where: { "()[];,".contains($0) }) { return nil }

        if saysServes || isServings(unit) {
            // "Serves 4 people" and "4 servings" are both just servings.
            guard unit.isEmpty || servingUnits.contains(unit.lowercased()) else { return nil }
            return .servings(amount: amount.amount, upper: amount.upper)
        }
        return .items(amount: amount.amount, upper: amount.upper, unit: unit)
    }

    /// The yield to display, or `nil` when nothing is known.
    ///
    /// When both parsed values and original text exist, the original text is
    /// used only if it says more (e.g. "Makes one 9-inch pie" vs. "Makes 1 pie").
    static func display(amount: Double?, upper: Double?, unit: String?, rawText: String?) -> Display? {
        let structured = amount.map { structuredDisplay(amount: $0, upper: upper, unit: unit) }
        let raw = rawText.flatMap(rawDisplay)

        switch (structured, raw) {
        case let (structured?, raw?):
            return addsInformation(raw, beyond: structured) ? raw : structured
        case let (structured?, nil):
            return structured
        case let (nil, raw?):
            return raw
        case (nil, nil):
            return nil
        }
    }

    /// Whether text is only a number or range, with no words: "4", "4–6".
    static func isBareNumber(_ text: String) -> Bool {
        tidy(text).wholeMatch(of: #/\d+(?:[.,]\d+)?(?:\s*(?:-|–|—|to)\s*\d+(?:[.,]\d+)?)?/#) != nil
    }

    // MARK: Structured values

    static func structuredDisplay(amount: Double, upper: Double?, unit: String?) -> Display {
        var number = RecipeQuantity.format(amount)
        if let upper, upper > amount {
            number += "–" + RecipeQuantity.format(upper)
        }
        let unit = unit?.trimmingCharacters(in: .whitespaces)

        if isServings(unit) {
            return Display(label: "Serves", value: number)
        }
        return Display(label: "Makes", value: "\(number) \(unit ?? "")")
    }

    // MARK: Original text

    /// Displays original yield text. Simple counts read like structured values
    /// ("4 servings" → "Serves 4", "24 cookies" → "Makes 24 cookies"); anything
    /// else is shown as written, only tidied.
    static func rawDisplay(_ text: String) -> Display? {
        let cleaned = tidy(text)
        guard !cleaned.isEmpty else { return nil }

        switch interpret(cleaned) {
        case let .servings(amount, upper):
            return structuredDisplay(amount: amount, upper: upper, unit: nil)
        case let .items(amount, upper, unit):
            return structuredDisplay(amount: amount, upper: upper, unit: unit)
        case nil:
            break
        }

        // Phrases that already say what they are ("Makes one 9-inch pie").
        let lower = cleaned.lowercased()
        if ["serves ", "makes ", "feeds ", "yields "].contains(where: lower.hasPrefix) {
            return Display(label: nil, value: cleaned.prefix(1).uppercased() + cleaned.dropFirst())
        }
        // Anything else ("About 2 dozen") gets a quiet "Yield" label.
        return Display(label: "Yield", value: cleaned)
    }

    /// Trims and collapses spaces, and drops trailing punctuation like a period.
    private static func tidy(_ text: String) -> String {
        var cleaned = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        while let last = cleaned.last, ".;,".contains(last) {
            cleaned.removeLast()
        }
        return cleaned
    }

    /// Whether original text includes words the structured version doesn't,
    /// ignoring yield wording like "serves" or "servings".
    private static func addsInformation(_ raw: Display, beyond structured: Display) -> Bool {
        let filler: Set<String> = [
            "serves", "serving", "servings", "makes", "yield", "yields", "feeds",
            "about", "approximately", "approx", "around", "a", "an", "of", "to",
        ]
        func words(_ text: String) -> Set<String> {
            Set(text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init))
        }
        return !words(raw.text).subtracting(words(structured.text)).subtracting(filler).isEmpty
    }

    // MARK: Entering amounts

    /// Reads an amount typed by the user: "4", "1.5", "4-6", "4–6", or "4 to 6".
    /// Returns `nil` for blank or unreadable text.
    static func parseAmount(_ text: String) -> (amount: Double, upper: Double?)? {
        let parts = text
            .replacingOccurrences(of: ",", with: ".")
            .replacingOccurrences(of: " to ", with: "-")
            .replacingOccurrences(of: "–", with: "-")
            .replacingOccurrences(of: "—", with: "-")
            .split(separator: "-")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard (1...2).contains(parts.count), let amount = Double(parts[0]), amount > 0 else {
            return nil
        }
        if parts.count == 2 {
            guard let upper = Double(parts[1]), upper > amount else { return nil }
            return (amount, upper)
        }
        return (amount, nil)
    }

    /// An amount as the user would type it, e.g. "4" or "4–6".
    static func amountText(amount: Double, upper: Double?) -> String {
        var text = RecipeQuantity.format(amount)
        if let upper { text += "–" + RecipeQuantity.format(upper) }
        return text
    }
}

extension RecipeVersion {
    /// This version's yield, ready to display. `nil` when none is known.
    var yieldDisplay: RecipeYield.Display? {
        RecipeYield.display(amount: yieldAmount, upper: yieldAmountUpper, unit: yieldUnit, rawText: yieldText)
    }
}
