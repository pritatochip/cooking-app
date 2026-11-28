//
//  IngredientParser.swift
//  CookingApp
//

import Foundation

/// Interprets one ingredient line, e.g. "2–3 tbsp butter, softened".
///
/// The same parser runs on every ingredient line, whatever its source (typed,
/// a website, pasted text, OCR). It only *adds* structure: the line itself is
/// stored unchanged as `Ingredient.rawText`, and any field the parser isn't
/// sure about is left `nil` rather than guessed.
nonisolated enum IngredientParser {

    /// Structured values for one line, matching `Ingredient`'s fields.
    struct Parsed: Equatable, Sendable {
        var quantity: Double?
        var quantityUpper: Double?
        /// The amount as written, e.g. "1 1/2", "2–3", or "about 2".
        var quantityText: String?
        /// The unit as written, e.g. "Tbsp".
        var unitText: String?
        /// The unit's standard name, e.g. "tablespoon".
        var normalizedUnit: String?
        var name: String?
        var preparation: String?

        static let empty = Parsed()
    }

    static func parse(_ line: String) -> Parsed {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        // Bullets and checkboxes aren't part of the ingredient.
        while let first = text.first, "•·◦‣▪▫■□▢☐-–—*✓✔".contains(first) {
            text = String(text.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty else { return .empty }

        var result = Parsed()
        var rest = Substring(text)

        if let amount = QuantityReader.read(from: rest) {
            result.quantity = amount.value
            result.quantityUpper = amount.upper
            result.quantityText = amount.text
            rest = amount.rest

            // A size in brackets right after the amount: "1 (14-ounce) can tomatoes".
            rest = skippingParenthetical(rest)

            if let unit = RecipeUnit.read(from: rest) {
                result.unitText = unit.text
                result.normalizedUnit = unit.normalized
                rest = unit.rest
                // An alternate measurement in brackets: "½ cup (113 g) butter".
                rest = skippingParenthetical(rest)
            }
            // "2 cups of flour"
            rest = rest.drop(while: \.isWhitespace)
            if rest.lowercased().hasPrefix("of ") {
                rest = rest.dropFirst(3)
            }

            // Another measurement outside brackets ("1 cup plus 2 tbsp flour",
            // "1 tsp vanilla, plus 1/2 tsp for the glaze") is more than one
            // amount can hold: keep the raw line only.
            if containsSeparateMeasurement(rest) {
                return .empty
            }
        }

        let (name, preparation) = splitPreparation(rest.trimmingCharacters(in: .whitespaces))
        result.name = name
        result.preparation = preparation
        return result
    }

    // MARK: Name and preparation

    /// Words that begin a preparation note after a comma ("softened",
    /// "finely chopped", "divided", "at room temperature").
    private static let preparationWords: Set<String> = [
        "softened", "melted", "divided", "chopped", "minced", "diced", "sliced", "grated",
        "shredded", "peeled", "crushed", "beaten", "cubed", "halved", "quartered", "packed",
        "sifted", "toasted", "drained", "rinsed", "cooled", "chilled", "cold", "warm", "hot",
        "juiced", "zested", "trimmed", "seeded", "pitted", "deveined", "torn", "mashed",
        "cooked", "uncooked", "thawed", "frozen", "optional", "separated", "whisked",
        "julienned", "smashed", "cored", "stemmed", "patted", "squeezed", "room", "at",
        "for", "plus", "to", "cut", "or", "if", "as", "such", "about", "preferably", "ideally",
        "lightly", "finely", "roughly", "coarsely", "thinly", "freshly", "well", "very", "loosely",
    ]

    /// Phrases that end a line as a note even without a comma ("Salt to taste",
    /// "Parsley for serving").
    private static let trailingNotes = [
        "to taste", "for serving", "for garnish", "for garnishing", "for dusting",
        "for greasing", "for frying", "as needed", "if needed", "(optional)", "optional",
    ]

    /// Splits "butter, softened" into ("butter", "softened"). A comma only
    /// splits when what follows clearly reads as a preparation note, so
    /// commas that are part of the ingredient ("chicken thighs, bone-in") stay.
    static func splitPreparation(_ text: String) -> (name: String?, preparation: String?) {
        var name = text
        var preparation: String?

        if let comma = text.firstIndex(of: ",") {
            let after = text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces)
            let firstWord = after.split(separator: " ").first.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) } ?? ""
            if !after.isEmpty, preparationWords.contains(firstWord) || (firstWord.hasSuffix("ed") && firstWord.count > 3) {
                name = String(text[..<comma])
                preparation = after
            }
        }

        if preparation == nil {
            let lower = name.lowercased()
            if let note = trailingNotes.first(where: { lower.hasSuffix(" " + $0) }) {
                preparation = String(name.suffix(note.count)).trimmingCharacters(in: CharacterSet(charactersIn: "()"))
                name = String(name.dropLast(note.count))
            }
        }

        let cleanName = name.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",;")))
        return (cleanName.isEmpty ? nil : cleanName, preparation)
    }

    // MARK: Helpers

    /// Skips one leading "( … )" group, e.g. "(14-ounce)" or "(113 g)".
    private static func skippingParenthetical(_ text: Substring) -> Substring {
        let trimmed = text.drop(while: \.isWhitespace)
        guard trimmed.first == "(", let close = trimmed.firstIndex(of: ")") else { return text }
        return trimmed[trimmed.index(after: close)...]
    }

    /// Whether text has an amount followed by a known unit outside brackets.
    private static func containsSeparateMeasurement(_ text: Substring) -> Bool {
        let unbracketed = text.replacingOccurrences(of: #"\([^)]*\)"#, with: " ", options: .regularExpression)
        var rest = Substring(unbracketed)
        while let digit = rest.firstIndex(where: { $0.isNumber || QuantityReader.vulgarFractions[$0] != nil }) {
            rest = rest[digit...]
            if let amount = QuantityReader.read(from: rest), RecipeUnit.read(from: amount.rest) != nil {
                return true
            }
            rest = rest.dropFirst()
        }
        return false
    }
}

// MARK: - Quantities

/// Reads an amount at the start of text: "2", "1.5", "1/2", "1 1/2", "1½",
/// "½", ranges ("2-3", "2–3", "2 to 3"), with an optional "about" / "~".
nonisolated enum QuantityReader {
    struct Amount: Equatable {
        var value: Double
        var upper: Double?
        /// As written, including any "about".
        var text: String
        var rest: Substring
    }

    static let vulgarFractions: [Character: Double] = [
        "½": 1.0 / 2, "⅓": 1.0 / 3, "⅔": 2.0 / 3, "¼": 1.0 / 4, "¾": 3.0 / 4,
        "⅕": 1.0 / 5, "⅖": 2.0 / 5, "⅗": 3.0 / 5, "⅘": 4.0 / 5, "⅙": 1.0 / 6,
        "⅚": 5.0 / 6, "⅛": 1.0 / 8, "⅜": 3.0 / 8, "⅝": 5.0 / 8, "⅞": 7.0 / 8,
    ]

    private static let approximations = ["about ", "approximately ", "approx. ", "approx ", "around ", "roughly ", "~"]

    static func read(from text: Substring) -> Amount? {
        let start = text.drop(while: \.isWhitespace)
        var rest = start

        // "about 2" — the number is kept; the word stays in quantityText.
        if let word = approximations.first(where: { rest.lowercased().hasPrefix($0) }) {
            rest = rest.dropFirst(word.count).drop(while: \.isWhitespace)
        }

        guard let (low, afterLow) = number(from: rest) else { return nil }
        var upper: Double?
        var end = afterLow

        // A range: "2-3", "2 – 3", "2 to 3".
        let separator = afterLow.drop(while: \.isWhitespace)
        for dash in ["-", "–", "—", "to "] where separator.lowercased().hasPrefix(dash) {
            if let (high, afterHigh) = number(from: separator.dropFirst(dash.count).drop(while: \.isWhitespace)), high > low {
                upper = high
                end = afterHigh
            }
            break
        }

        // The amount must end cleanly: "2 cups", "2,", "2 (14-ounce)", or a unit
        // attached directly ("200g") — but not "7UP", "9-inch", or "2%".
        if let next = end.first, !next.isWhitespace, !"(,".contains(next) {
            guard next.isLetter, RecipeUnit.read(from: end) != nil else { return nil }
        }

        let written = String(start[..<end.startIndex]).trimmingCharacters(in: .whitespaces)
        return Amount(value: low, upper: upper, text: written, rest: end)
    }

    /// One number: mixed ("1 1/2", "1½", "1 ½"), fraction ("1/2", "1⁄2"),
    /// vulgar fraction ("½"), decimal ("1.5"), or whole ("2").
    private static func number(from text: Substring) -> (Double, Substring)? {
        if let first = text.first, let fraction = vulgarFractions[first] {
            return (fraction, text.dropFirst())
        }
        // ASCII digits only: in Swift Regex `\d` also matches "½", which would
        // swallow "1½" as a single unreadable number.
        guard let whole = text.prefixMatch(of: #/[0-9]+(?:\.[0-9]+)?/#) else { return nil }
        let wholeText = String(whole.output)
        let rest = text[whole.range.upperBound...]

        // "1/2" or "1⁄2"
        if let slash = rest.prefixMatch(of: #/\s*[\/⁄]\s*([0-9]+)/#), !wholeText.contains("."),
           let numerator = Double(wholeText), let denominator = Double(slash.output.1), denominator > 0 {
            return (numerator / denominator, rest[slash.range.upperBound...])
        }
        guard let value = Double(wholeText) else { return nil }

        // A fraction after a whole number: "1½", "1 ½", "1 1/2".
        if !wholeText.contains(".") {
            let spaced = rest.drop(while: { $0 == " " })
            if let first = spaced.first, let fraction = vulgarFractions[first] {
                return (value + fraction, spaced.dropFirst())
            }
            if rest.first == " ", let mixed = spaced.prefixMatch(of: #/([0-9]+)\s*[\/⁄]\s*([0-9]+)/#),
               let numerator = Double(mixed.output.1), let denominator = Double(mixed.output.2),
               denominator > 0, numerator < denominator {
                return (value + numerator / denominator, spaced[mixed.range.upperBound...])
            }
        }
        return (value, rest)
    }
}

// MARK: - Units

/// Recognized recipe units and their standard names. Only words in this
/// table count as units; anything else is left as part of the ingredient name.
nonisolated enum RecipeUnit {
    /// Spelling as written (lowercased, without a trailing period) → standard name.
    static let normalizedNames: [String: String] = {
        var table: [String: String] = [:]
        func add(_ name: String, _ spellings: [String]) {
            for spelling in spellings { table[spelling] = name }
        }
        // Volume
        add("cup", ["cup", "cups", "c"])
        // "T"/"t" (tablespoon/teaspoon by case) are too easy to misread, so they aren't units.
        add("tablespoon", ["tablespoon", "tablespoons", "tbsp", "tbsps", "tbs", "tbl"])
        add("teaspoon", ["teaspoon", "teaspoons", "tsp", "tsps"])
        add("fluid ounce", ["fl oz", "fl. oz", "fluid ounce", "fluid ounces"])
        add("milliliter", ["ml", "milliliter", "milliliters", "millilitre", "millilitres", "mls"])
        add("liter", ["l", "liter", "liters", "litre", "litres"])
        add("pint", ["pint", "pints", "pt"])
        add("quart", ["quart", "quarts", "qt"])
        add("gallon", ["gallon", "gallons", "gal"])
        // Weight
        add("ounce", ["oz", "ounce", "ounces"])
        add("pound", ["lb", "lbs", "pound", "pounds"])
        add("gram", ["g", "gram", "grams"])
        add("kilogram", ["kg", "kgs", "kilogram", "kilograms"])
        add("milligram", ["mg", "milligram", "milligrams"])
        // Counts and containers
        add("clove", ["clove", "cloves"])
        add("can", ["can", "cans"])
        add("stick", ["stick", "sticks"])
        add("slice", ["slice", "slices"])
        add("bunch", ["bunch", "bunches"])
        add("sprig", ["sprig", "sprigs"])
        add("package", ["package", "packages", "pkg", "pkgs"])
        add("packet", ["packet", "packets"])
        add("jar", ["jar", "jars"])
        add("bottle", ["bottle", "bottles"])
        add("pinch", ["pinch", "pinches"])
        add("dash", ["dash", "dashes"])
        add("head", ["head", "heads"])
        add("stalk", ["stalk", "stalks"])
        add("piece", ["piece", "pieces"])
        add("handful", ["handful", "handfuls"])
        return table
    }()

    struct Match: Equatable {
        /// As written, e.g. "Tbsp." or "cups".
        var text: String
        var normalized: String
        var rest: Substring
    }

    /// The unit at the start of text, if it's one in the table.
    static func read(from text: Substring) -> Match? {
        let start = text.drop(while: \.isWhitespace)
        // Two-word units first ("fl oz"), then one word.
        for wordCount in [2, 1] {
            guard let match = start.prefixMatch(of: wordCount == 2
                ? #/([A-Za-z]+\.?\s+[A-Za-z]+)\.?(?=$|[\s,;()])/#
                : #/([A-Za-z]+)\.?(?=$|[\s,;()])/#)
            else { continue }
            let written = String(start[..<match.range.upperBound])
            let key = written.lowercased().replacingOccurrences(of: ".", with: "")
                .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            // Single letters are only units as "c", "l"/"L", or "g" — never "A" or "I".
            if let normalized = normalizedNames[key], isAcceptableSpelling(String(match.output.1)) {
                return Match(text: written, normalized: normalized, rest: start[match.range.upperBound...])
            }
        }
        return nil
    }

    private static func isAcceptableSpelling(_ word: String) -> Bool {
        guard word.count == 1 else { return true }
        return ["c", "l", "L", "g"].contains(word)
    }

    /// The standard name for a unit word, or `nil` if it isn't a known unit.
    static func normalized(_ word: String) -> String? {
        normalizedNames[word.lowercased().replacingOccurrences(of: ".", with: "").trimmingCharacters(in: .whitespaces)]
    }
}
