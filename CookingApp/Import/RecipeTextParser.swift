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
        /// Explicitly labeled details, e.g. "Serves 4" or "Prep Time: 15 minutes".
        var metadata = Metadata()
        /// Text from labeled sections such as "Notes", "Tips", or "Storage".
        var notes: String?
        /// `true` when the structure was guessed rather than clearly marked
        /// (e.g. no "Ingredients"/"Instructions" headings were found).
        var isUncertain = false
    }

    /// Yield and times found on clearly labeled lines. Only the first of each counts.
    struct Metadata: Equatable, Sendable {
        /// The yield line as written, e.g. "Serves 4" or "Yield: 12 cookies".
        var yieldText: String?
        var prepTimeMinutes: Int?
        var cookTimeMinutes: Int?
        var totalTimeMinutes: Int?
        var additionalTimeMinutes: Int?
        /// e.g. "Chill" or "Rest".
        var additionalTimeLabel: String?

        var isEmpty: Bool { self == Metadata() }
    }

    // MARK: - Parsing

    static func parse(_ text: String) -> Result {
        let lines = prepareLines(text)

        // Split the text into sections at headings like "Ingredients" or "Method".
        var preamble: [Line] = []
        var ingredientLines: [Line] = []
        var instructionLines: [Line] = []
        /// Lines that aren't metadata or notes, for text with no headings at all.
        var bodyLines: [Line] = []
        var noteGroups: [(label: String?, lines: [String])] = []
        var metadata = Metadata()
        var foundIngredientHeading = false
        var foundInstructionHeading = false

        enum Section { case preamble, ingredients, instructions, notes, ignored }
        var section = Section.preamble

        for line in lines {
            // Labeled details ("Serves 4", "Prep Time: 15 min") are read first, so
            // "Preparation: 15 minutes" isn't mistaken for an Instructions heading.
            // Inside steps and notes, such wording is left as written.
            if section != .instructions, section != .notes,
               let items = metadataItems(in: line.text) {
                metadata.add(items)
                continue
            }
            if let (kind, remainder) = heading(in: line.text) {
                switch kind {
                case .ingredients: section = .ingredients; foundIngredientHeading = true
                case .instructions: section = .instructions; foundInstructionHeading = true
                case .notes:
                    section = .notes
                    noteGroups.append((label: noteLabel(in: line.text), lines: []))
                case .ignored: section = .ignored
                }
                // "Ingredients: 2 cups flour" — keep the content after the heading.
                if let remainder {
                    let content = Line(text: remainder, hadBullet: false)
                    switch section {
                    case .ingredients: ingredientLines.append(content)
                    case .instructions: instructionLines.append(content)
                    case .notes: noteGroups[noteGroups.count - 1].lines.append(remainder)
                    case .preamble, .ignored: break
                    }
                }
                continue
            }
            switch section {
            case .preamble: preamble.append(line)
            case .ingredients: ingredientLines.append(line)
            case .instructions: instructionLines.append(line)
            case .notes:
                if !line.isBlank { noteGroups[noteGroups.count - 1].lines.append(line.text) }
            case .ignored: break
            }
            if section != .notes, section != .ignored {
                bodyLines.append(line)
            }
        }

        var result = Result()
        result.metadata = metadata
        result.notes = notesText(from: noteGroups)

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
            let content = bodyLines.filter { !$0.isBlank }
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

    /// `.notes` sections are kept as recipe notes; `.ignored` sections (nutrition
    /// facts) are left out of the recipe but remain in the original text.
    enum HeadingKind { case ingredients, instructions, notes, ignored }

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
        let noteHeadings: Set<String> = [
            "notes", "note", "tips", "tip", "recipe notes", "recipe note", "cook's notes", "chef's notes",
            "storage", "storage tips", "to store", "make ahead", "make-ahead", "substitutions",
        ]
        let ignoredHeadings: Set<String> = ["nutrition", "nutrition facts", "nutrition information"]

        if ingredientHeadings.contains(key) { return (.ingredients, remainder) }
        if instructionHeadings.contains(key) { return (.instructions, remainder) }
        if noteHeadings.contains(key) { return (.notes, remainder) }
        if ignoredHeadings.contains(key) { return (.ignored, nil) }
        return nil
    }

    // MARK: - Notes

    /// The heading's own wording, e.g. "Storage" from "STORAGE:" or "📝 Storage".
    static func noteLabel(in line: String) -> String? {
        let label = line.split(separator: ":", maxSplits: 1).first.map(String.init) ?? line
        let trimmed = label.trimmingCharacters(in: CharacterSet.letters.inverted)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Note sections as one text. A lone "Notes" section is just its lines; other
    /// or multiple sections keep their heading ("Storage:") so nothing is mixed up.
    static func notesText(from groups: [(label: String?, lines: [String])]) -> String? {
        let groups = groups.filter { !$0.lines.isEmpty }
        guard !groups.isEmpty else { return nil }
        let isPlainNotes = groups.count == 1 && ["notes", "note", "recipe notes", "recipe note"]
            .contains(groups[0].label?.lowercased() ?? "notes")

        return groups.map { group in
            let body = group.lines.joined(separator: "\n")
            guard !isPlainNotes, let label = group.label else { return body }
            return "\(label):\n\(body)"
        }.joined(separator: "\n\n")
    }

    // MARK: - Labeled details

    enum MetadataItem: Equatable {
        case yield(String)
        case prep(Int)
        case cook(Int)
        case total(Int)
        case additional(Int, label: String)
    }

    private static let yieldLabel = #/^(?:serves|servings|yield|yields|makes|feeds)\b/#.ignoresCase()

    /// "Prep Time: 15 minutes", "Cook: 45 min", "Chill time 2 hrs". A label must be
    /// followed by "time" or a colon/dash, so a step like "Bake 30 minutes" doesn't match.
    private static let timeLabel = #/(?i)\b(prep(?:aration)?|cook(?:ing)?|bak(?:e|ing)|total|chill(?:ing)?|rest(?:ing)?|inactive|ris(?:e|ing)|proof(?:ing)?|marinat(?:e|ing)|freez(?:e|ing)|cool(?:ing)?)(?:\s+time\s*[:\-–]?|\s*[:\-–])\s*(\d+(?:\.\d+)?\s*(?:days?|hours?|hrs?|hr|h|minutes?|mins?|m)\b(?:\s*(?:and\s+)?\d+(?:\.\d+)?\s*(?:hours?|hrs?|hr|h|minutes?|mins?|m)\b)*)/#

    /// The labeled details on a line, or `nil` unless the *whole* line is made of
    /// them (separated by "|", "•", or "·"). A line with any other wording is
    /// left alone, so nothing is pulled out of a sentence.
    static func metadataItems(in text: String) -> [MetadataItem]? {
        let line = text.trimmingCharacters(in: .whitespaces)
        guard !line.isEmpty, line.count <= 120 else { return nil }

        var items: [MetadataItem] = []
        for segment in line.split(whereSeparator: { "|•·".contains($0) }) {
            let part = segment.trimmingCharacters(in: .whitespaces)
            guard !part.isEmpty else { continue }

            // "Serves 4", "Servings: 6", "Yield: 12 cookies", "Makes 1 loaf" —
            // only when RecipeYield can read it as an amount.
            if part.count <= 40, part.firstMatch(of: yieldLabel) != nil, RecipeYield.interpret(part) != nil {
                items.append(.yield(part))
                continue
            }

            var leftover = part
            var found: [MetadataItem] = []
            for match in part.matches(of: timeLabel) {
                guard let minutes = RecipeDuration.minutes(fromWords: String(match.output.2)), minutes > 0 else {
                    return nil
                }
                found.append(timeItem(label: String(match.output.1), minutes: minutes))
                leftover = leftover.replacingOccurrences(of: String(match.output.0), with: " ")
            }
            let rest = leftover.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".,;/-–")))
            guard !found.isEmpty, rest.isEmpty else { return nil }
            items.append(contentsOf: found)
        }
        return items.isEmpty ? nil : items
    }

    private static func timeItem(label: String, minutes: Int) -> MetadataItem {
        let word = label.lowercased()
        if word.hasPrefix("prep") { return .prep(minutes) }
        if word.hasPrefix("cook") || word.hasPrefix("bak") { return .cook(minutes) }
        if word.hasPrefix("total") { return .total(minutes) }
        let names = ["chill": "Chill", "rest": "Rest", "inac": "Inactive", "ris": "Rise", "proo": "Proof",
                     "mari": "Marinate", "free": "Freeze", "cool": "Cool"]
        let name = names.first { word.hasPrefix($0.key) }?.value ?? "Rest"
        return .additional(minutes, label: name)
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

extension RecipeTextParser.Metadata {
    /// Records items, keeping the first value found for each field.
    nonisolated mutating func add(_ items: [RecipeTextParser.MetadataItem]) {
        for item in items {
            switch item {
            case .yield(let text): if yieldText == nil { yieldText = text }
            case .prep(let minutes): if prepTimeMinutes == nil { prepTimeMinutes = minutes }
            case .cook(let minutes): if cookTimeMinutes == nil { cookTimeMinutes = minutes }
            case .total(let minutes): if totalTimeMinutes == nil { totalTimeMinutes = minutes }
            case .additional(let minutes, let label):
                if additionalTimeMinutes == nil {
                    additionalTimeMinutes = minutes
                    additionalTimeLabel = label
                }
            }
        }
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
        draft.notes = parsed.notes ?? ""

        // Labeled yield and times, read with the same helpers as website imports.
        let metadata = parsed.metadata
        if let yield = metadata.yieldText {
            // Yield lines are only found when labeled ("Serves 4", "Yield: 12 cookies"),
            // so `RecipeYield` reads the label; a bare number is never taken as servings.
            draft.details.setImportedYield(yield, bareNumberMeansServings: false)
        }
        draft.details.prepTimeMinutes = metadata.prepTimeMinutes
        draft.details.cookTimeMinutes = metadata.cookTimeMinutes
        draft.details.totalTimeMinutes = metadata.totalTimeMinutes
        draft.details.additionalTimeMinutes = metadata.additionalTimeMinutes
        draft.details.additionalTimeLabel = metadata.additionalTimeLabel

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
