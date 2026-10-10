//
//  RecipeTextParser.swift
//  CookingApp
//

import Foundation

/// Turns free-form recipe text — from photos, screenshots, or pasted text —
/// into a title, ingredients, and instructions.
///
/// It's deliberately conservative: it only fills a field when the text gives
/// good evidence for it (a heading like "Ingredients", lines that start with
/// quantities, numbered steps…). It never invents content. Anything it can't
/// place stays in the original text, which the user can see while reviewing.
///
/// This knows nothing about OCR, so the same parser handles every text source.
nonisolated enum RecipeTextParser {

    struct Result: Equatable, Sendable {
        var title: String?
        var ingredients: [String] = []
        var instructions: [String] = []
        /// `true` when the structure was guessed rather than clearly marked
        /// (e.g. no "Ingredients"/"Instructions" headings were found).
        var isUncertain = false
    }

    // MARK: - Parsing

    static func parse(_ text: String) -> Result {
        let lines = prepareLines(text)

        // Split the text into sections at headings like "Ingredients" or "Method".
        var preamble: [Line] = []
        var ingredientLines: [Line] = []
        var instructionLines: [Line] = []
        var foundIngredientHeading = false
        var foundInstructionHeading = false

        enum Section { case preamble, ingredients, instructions, ignored }
        var section = Section.preamble

        for line in lines {
            if let (kind, remainder) = heading(in: line.text) {
                switch kind {
                case .ingredients: section = .ingredients; foundIngredientHeading = true
                case .instructions: section = .instructions; foundInstructionHeading = true
                case .notes: section = .ignored
                }
                // "Ingredients: 2 cups flour" — keep the content after the heading.
                if let remainder {
                    let content = Line(text: remainder, hadBullet: false)
                    if section == .ingredients { ingredientLines.append(content) }
                    if section == .instructions { instructionLines.append(content) }
                }
                continue
            }
            switch section {
            case .preamble: preamble.append(line)
            case .ingredients: ingredientLines.append(line)
            case .instructions: instructionLines.append(line)
            case .ignored: break
            }
        }

        var result = Result()

        if foundIngredientHeading || foundInstructionHeading {
            // Structured text: trust the headings.
            result.title = pickTitle(from: preamble)

            if !foundIngredientHeading {
                // Steps were labeled but ingredients weren't: take a clear run of
                // ingredient-looking lines just before the steps.
                ingredientLines = trailingIngredientRun(in: preamble)
                result.isUncertain = true
            }

            if !foundInstructionHeading {
                // Ingredients were labeled but steps weren't: the steps usually
                // start at the first line that reads like a sentence.
                if let split = ingredientLines.firstIndex(where: { isStepLike($0.text) && !isIngredientLike($0) }) {
                    instructionLines = Array(ingredientLines[split...])
                    ingredientLines = Array(ingredientLines[..<split])
                }
                result.isUncertain = true
            }

            result.ingredients = mergeIngredientLines(ingredientLines)
            result.instructions = mergeStepLines(instructionLines)
        } else {
            // Unstructured text: only pick out what clearly looks like a recipe.
            result.isUncertain = true
            let content = lines.filter { !$0.isBlank }
            guard let firstIngredient = content.firstIndex(where: isIngredientLike) else {
                result.title = pickTitle(from: content)
                return result
            }
            result.title = pickTitle(from: Array(content[..<firstIngredient]))

            // The ingredient block: ingredient lines (and short group labels) in a row.
            var index = firstIngredient
            var block: [Line] = []
            while index < content.count {
                let line = content[index]
                if isIngredientLike(line) || isSubheading(line.text) || isWrappedContinuation(line, after: block.last) {
                    block.append(line)
                    index += 1
                } else {
                    break
                }
            }

            // Only treat it as an ingredient list if there's more than one ingredient.
            if block.filter(isIngredientLike).count >= 2 {
                result.ingredients = mergeIngredientLines(block)
                let rest = Array(content[index...])
                if rest.contains(where: { isStepLike($0.text) }) {
                    result.instructions = mergeStepLines(rest.filter { !isNoise($0.text) })
                }
            }
        }

        return result
    }

    // MARK: - Lines

    struct Line: Equatable {
        var text: String
        /// Whether the line started with a bullet like "•" or "-" (a strong list signal).
        var hadBullet: Bool
        var isBlank: Bool { text.isEmpty }
    }

    /// Splits text into trimmed lines, removes common bullets, and drops
    /// social-media interface text. Blank lines are kept as paragraph breaks.
    static func prepareLines(_ text: String) -> [Line] {
        text.components(separatedBy: .newlines).compactMap { raw in
            var line = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            var hadBullet = false
            if let first = line.first, "•·◦‣▪▫■□▢☐-–—*✓✔".contains(first) {
                line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                hadBullet = true
            }
            if isNoise(line) { return nil }
            return Line(text: line, hadBullet: hadBullet)
        }
    }

    /// Text from app interfaces (likes, buttons, timestamps, hashtags) that is never recipe content.
    static func isNoise(_ line: String) -> Bool {
        let lower = line.lowercased()
        let exact: Set<String> = [
            "follow", "following", "like", "reply", "share", "save", "send", "more", "...more", "…more",
            "see translation", "view replies", "hide replies", "add a comment...", "add a comment…",
            "instagram", "tiktok", "reels", "home", "search", "profile", "edited",
        ]
        if exact.contains(lower) { return true }
        if lower.hasPrefix("liked by ") || lower.hasPrefix("view all ") { return true }
        // "12 likes", "1,234 likes", "3h", "2 days ago"
        if lower.wholeMatch(of: /[\d,.]+k? likes?/) != nil { return true }
        if lower.wholeMatch(of: /\d+\s?[smhdw]/) != nil { return true }
        if lower.wholeMatch(of: /\d+ (seconds?|minutes?|hours?|days?|weeks?) ago/) != nil { return true }
        // Lines made only of hashtags/mentions.
        let words = lower.split(separator: " ")
        if !words.isEmpty, words.allSatisfy({ $0.hasPrefix("#") }) { return true }
        return false
    }

    // MARK: - Headings

    enum HeadingKind { case ingredients, instructions, notes }

    /// Recognizes headings like "INGREDIENTS", "Directions:", "📝 Method", "How to make it".
    /// Returns any text after a colon on the same line ("Ingredients: 2 eggs").
    static func heading(in line: String) -> (HeadingKind, String?)? {
        guard !line.isEmpty, line.count <= 60 else { return nil }

        var label = line
        var remainder: String?
        if let colon = line.firstIndex(of: ":") {
            label = String(line[..<colon])
            let after = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            remainder = after.isEmpty ? nil : after
        }

        // Normalize: lowercase, drop emoji/punctuation at the ends, drop "(serves 4)" etc.
        var key = label.lowercased()
        if let paren = key.firstIndex(of: "(") { key = String(key[..<paren]) }
        key = key.trimmingCharacters(in: CharacterSet.letters.inverted)
        guard !key.isEmpty, key.count <= 30, !key.contains(where: \.isNumber) else { return nil }

        let ingredientHeadings: Set<String> = [
            "ingredients", "ingredient", "ingredient list", "you'll need", "you will need",
            "what you'll need", "what you need", "shopping list", "for the recipe",
        ]
        let instructionHeadings: Set<String> = [
            "directions", "direction", "instructions", "instruction", "method", "preparation",
            "steps", "step by step", "how to make", "how to make it", "how to", "procedure", "to make",
        ]
        let noteHeadings: Set<String> = ["notes", "note", "tips", "recipe notes", "nutrition", "storage"]

        if ingredientHeadings.contains(key) { return (.ingredients, remainder) }
        if instructionHeadings.contains(key) { return (.instructions, remainder) }
        if noteHeadings.contains(key) { return (.notes, nil) }
        return nil
    }

    // MARK: - Line classification

    private static let quantityStart = #/^(about |approx\.? |~)?(\d+\s*[½⅓⅔¼¾⅛⅜⅝⅞]|\d+\s+\d+/\d+|\d+([.,/]\d+)?(\s*(-|–|to)\s*\d+([.,/]\d+)?)?|[½⅓⅔¼¾⅕⅛⅜⅝⅞]|(a|an|one|two|three|four|five|six|half|a few|a pinch of|pinch of|a handful of|handful of)\s)/#.ignoresCase()

    private static let unitWord = #/\b(cups?|c\.|tbsps?|tbs|tbl|tablespoons?|tsps?|teaspoons?|oz|ounces?|lbs?|pounds?|g|grams?|kg|kilograms?|mg|ml|millilit(er|re)s?|l|lit(er|re)s?|cloves?|pinch(es)?|dash(es)?|cans?|sticks?|slices?|bunch(es)?|handfuls?|sprigs?|packages?|pkgs?|packets?|quarts?|qt|pints?|pt|pieces?|heads?|stalks?|knobs?|jars?|bottles?|scoops?)\b/#.ignoresCase()

    private static let numberedStep = #/^(step\s*\d+\s*[:.)\-–]?|\d+\s*[.)])\s*/#.ignoresCase()

    private static let cookingVerbs: Set<String> = [
        "preheat", "heat", "mix", "stir", "add", "combine", "whisk", "beat", "bake", "cook", "place", "pour",
        "bring", "remove", "serve", "season", "transfer", "let", "fold", "chop", "slice", "toss", "simmer",
        "boil", "roast", "grill", "fry", "saute", "sauté", "cream", "line", "grease", "spread", "sprinkle",
        "top", "garnish", "cover", "refrigerate", "chill", "drain", "blend", "knead", "roll", "cut", "mince",
        "dice", "melt", "marinate", "rinse", "wash", "peel", "reduce", "scoop", "shape", "brush", "spoon",
        "arrange", "set", "allow", "repeat", "finish", "enjoy", "using", "in", "once", "meanwhile", "while",
    ]

    /// Whether a line reads like an ingredient: "2 cups flour", "½ tsp salt", "• 3 eggs", "Salt to taste".
    static func isIngredientLike(_ line: Line) -> Bool {
        let text = line.text
        guard !text.isEmpty, text.count <= 90 else { return false }
        if text.firstMatch(of: numberedStep) != nil, startsWithStepWording(text) { return false }

        let words = text.split(separator: " ").count
        let lower = text.lowercased()
        let startsWithQuantity = text.firstMatch(of: quantityStart) != nil
        let hasUnit = text.firstMatch(of: unitWord) != nil
        let isSeasoning = lower.hasSuffix("to taste") || lower.contains("for serving") || lower.contains("for garnish")

        if startsWithQuantity && (hasUnit || words <= 8) { return true }
        if hasUnit && text.contains(where: \.isNumber) && words <= 12 { return true }
        if isSeasoning && words <= 8 { return true }
        // A short bulleted line without sentence punctuation is almost always an ingredient.
        if line.hadBullet && words <= 10 && !text.hasSuffix(".") { return true }
        return false
    }

    /// Whether a line reads like a step: numbered, or a sentence that starts with a cooking verb.
    static func isStepLike(_ text: String) -> Bool {
        guard !text.isEmpty else { return false }
        if text.firstMatch(of: numberedStep) != nil, startsWithStepWording(text) { return true }
        let words = text.split(separator: " ")
        if let first = words.first?.lowercased().trimmingCharacters(in: .punctuationCharacters),
           cookingVerbs.contains(first), words.count >= 3 {
            return true
        }
        return words.count >= 8 && (text.hasSuffix(".") || text.hasSuffix("!"))
    }

    /// For "1. Preheat the oven" (a step) vs "1 cup flour" (an ingredient): after the
    /// number, does the line continue with words rather than a unit?
    private static func startsWithStepWording(_ text: String) -> Bool {
        guard let match = text.firstMatch(of: numberedStep) else { return false }
        let rest = text[match.range.upperBound...]
        guard let firstWord = rest.split(separator: " ").first else { return false }
        return firstWord.first?.isLetter == true && firstWord.firstMatch(of: unitWord) == nil
    }

    /// Short lines like "For the sauce:" that group ingredients or steps.
    static func isSubheading(_ text: String) -> Bool {
        text.hasSuffix(":") && text.count <= 40 && heading(in: text) == nil
    }

    /// A line that continues the previous one because the text was wrapped,
    /// e.g. "1 cup butter, softened to room" + "temperature".
    private static func isWrappedContinuation(_ line: Line, after previous: Line?) -> Bool {
        guard let previous, !previous.isBlank, !line.isBlank, !line.hadBullet,
              let first = line.text.first, first.isLowercase else { return false }
        return !(previous.text.last.map { ".!?:".contains($0) } ?? false)
    }

    // MARK: - Assembling fields

    /// The first line that looks like a recipe name: short, not an ingredient or a step,
    /// not a username, hashtag, link, or "Serves 4"-style detail.
    static func pickTitle(from lines: [Line]) -> String? {
        for line in lines where !line.isBlank {
            let text = line.text
            let words = text.split(separator: " ")
            guard text.count >= 3, text.count <= 70, words.count <= 12,
                  text.contains(where: \.isLetter),
                  !text.hasPrefix("@"), !text.hasPrefix("#"),
                  !text.lowercased().contains("http"), !text.lowercased().hasPrefix("www."),
                  !isIngredientLike(line), text.firstMatch(of: numberedStep) == nil,
                  !isRecipeDetail(text) else { continue }
            // Lines starting in lowercase are usually chatter ("so I made this again lol")
            // or a username ("bakername"), not a recipe name.
            if text.first?.isLowercase == true { continue }
            // Long sentences are descriptions, not titles.
            if words.count > 6, text.hasSuffix(".") { continue }
            return text.trimmingCharacters(in: CharacterSet(charactersIn: ":-–— "))
        }
        return nil
    }

    /// "Serves 4", "Prep time: 10 min", "Makes 24 cookies", "350 kcal".
    private static func isRecipeDetail(_ text: String) -> Bool {
        let lower = text.lowercased()
        let markers = ["serves", "servings", "yield", "makes", "prep", "cook time", "total time", "min", "hour", "kcal", "calories"]
        return text.contains(where: \.isNumber) && markers.contains(where: lower.contains)
    }

    /// The run of ingredient-looking lines at the end of a block.
    private static func trailingIngredientRun(in lines: [Line]) -> [Line] {
        var run: [Line] = []
        for line in lines.reversed() where !line.isBlank {
            if isIngredientLike(line) || isSubheading(line.text) {
                run.insert(line, at: 0)
            } else if !run.isEmpty {
                break
            }
        }
        return run.filter(isIngredientLike).count >= 2 ? run : []
    }

    /// One ingredient per line, rejoining lines that were wrapped.
    static func mergeIngredientLines(_ lines: [Line]) -> [String] {
        var result: [Line] = []
        for line in lines where !line.isBlank {
            if !isIngredientLike(line), !isSubheading(line.text), isWrappedContinuation(line, after: result.last) {
                result[result.count - 1].text += " " + line.text
            } else {
                result.append(line)
            }
        }
        return result.map(\.text)
    }

    /// One step per line, rejoining sentences that were wrapped across lines.
    ///
    /// - Numbered text ("1.", "Step 2"): every unnumbered line continues the current step.
    /// - Unnumbered text: a new step starts after a blank line, or when the previous
    ///   line finished a sentence and this one starts with a capital letter.
    static func mergeStepLines(_ lines: [Line]) -> [String] {
        let isNumbered = lines.contains { $0.text.firstMatch(of: numberedStep) != nil && startsWithStepWording($0.text) }
        var steps: [String] = []
        var afterBlank = true

        for line in lines {
            if line.isBlank {
                afterBlank = true
                continue
            }
            defer { afterBlank = false }
            let text = line.text

            guard let previous = steps.last else {
                steps.append(text)
                continue
            }

            let startsNew: Bool
            if isSubheading(text) || line.hadBullet {
                startsNew = true
            } else if isNumbered {
                startsNew = text.firstMatch(of: numberedStep) != nil && startsWithStepWording(text)
            } else {
                let previousEnded = previous.last.map { ".!?:)".contains($0) } ?? true
                let startsUpper = text.first?.isUppercase ?? false
                startsNew = afterBlank || (previousEnded && startsUpper)
            }

            if startsNew {
                steps.append(text)
            } else {
                steps[steps.count - 1] += " " + text
            }
        }
        return steps
    }
}

// MARK: - Building a draft from text

extension ImportDraft {
    /// A draft from free-form recipe text (photos, screenshots, or pasted text).
    ///
    /// - Parameters:
    ///   - text: The text to parse.
    ///   - originalText: The text to show the user as "Original extracted text"
    ///     (may include page markers). Defaults to `text`.
    ///   - method: How the text was obtained.
    static func fromText(_ text: String, originalText: String? = nil, method: ImportMethod) -> ImportDraft {
        let parsed = RecipeTextParser.parse(text)

        var draft = ImportDraft()
        draft.title = parsed.title ?? ""
        draft.ingredients = parsed.ingredients.joined(separator: "\n")
        draft.instructions = parsed.instructions.joined(separator: "\n")
        draft.importMethod = method
        draft.rawText = originalText ?? text

        // Text doesn't reliably say where a recipe came from, so the source starts
        // unspecified and the user can fill it in. Nothing is auto-detected here.
        draft.chosenSourceType = nil

        if parsed.title == nil {
            draft.warnings.append("Add a title for this recipe.")
        }
        if parsed.ingredients.isEmpty {
            draft.warnings.append("We couldn't find the ingredients. You can copy them from the original text below.")
        }
        if parsed.instructions.isEmpty {
            draft.warnings.append("We couldn't find the instructions. You can copy them from the original text below.")
        }
        draft.needsReview = parsed.isUncertain || !draft.warnings.isEmpty
        return draft
    }
}
