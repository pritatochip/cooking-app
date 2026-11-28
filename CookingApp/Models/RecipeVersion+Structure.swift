//
//  RecipeVersion+Structure.swift
//  CookingApp
//

import Foundation
import SwiftData

// MARK: - Building structured content

extension RecipeVersion {
    /// The current structured-content format. Bump this only together with
    /// a migration step that knows how to upgrade older formats.
    ///
    /// - 1: sections, ingredients, and steps built from the text (raw lines only).
    /// - 2: each ingredient's quantity, unit, name, and preparation parsed from its line.
    static let currentStructureFormat = 2

    /// Builds ingredient and instruction sections from this version's text,
    /// and upgrades structure built by older formats.
    ///
    /// Conservative on purpose: each non-blank line becomes one ingredient or
    /// step with its text kept as-is, and a short line ending in ":" (like
    /// "For the dough:") starts a new titled section. Each ingredient line is
    /// then read by `IngredientParser`; anything it isn't sure about stays `nil`.
    ///
    /// Idempotent: it does nothing once `structureFormat` is current, it never
    /// adds sections to a version that already has some, and it never overwrites
    /// parsed fields that are already filled in. Returns `true` if anything changed.
    ///
    /// - Parameter explicitHeadings: Heading lines a trusted import source marked
    ///   as section headings, kept even if they wouldn't pass the free-text guess.
    @discardableResult
    func buildStructureFromTextIfNeeded(in context: ModelContext, explicitHeadings: Set<String> = []) -> Bool {
        guard structureFormat < Self.currentStructureFormat else { return false }

        if ingredientSections.isEmpty {
            let groups = RecipeTextStructurer.groups(from: ingredients, explicitHeadings: explicitHeadings)
            for (sectionIndex, group) in groups.enumerated() {
                let section = IngredientSection(sortIndex: sectionIndex, title: group.title)
                context.insert(section)
                section.version = self
                for (lineIndex, line) in group.lines.enumerated() {
                    let ingredient = Ingredient(sortIndex: lineIndex, rawText: line)
                    ingredient.applyParsedValues(IngredientParser.parse(line))
                    context.insert(ingredient)
                    ingredient.section = section
                }
            }
        } else if structureFormat < 2 {
            // Format 1 stored raw lines only: fill in parsed values from each
            // ingredient's own raw line. Fields that already have values are left alone.
            for ingredient in ingredientSections.flatMap(\.ingredients) where !ingredient.hasAnyParsedValue {
                ingredient.applyParsedValues(IngredientParser.parse(ingredient.rawText))
            }
        }

        if instructionSections.isEmpty {
            let sections = RecipeTextStructurer.stepSections(from: instructions, explicitHeadings: explicitHeadings)
            for (sectionIndex, group) in sections.enumerated() {
                let section = InstructionSection(sortIndex: sectionIndex, title: group.title)
                context.insert(section)
                section.version = self
                for (lineIndex, line) in group.steps.enumerated() {
                    let step = InstructionStep(sortIndex: lineIndex, rawText: line.rawText, text: line.text)
                    context.insert(step)
                    step.section = section
                }
            }
        }

        structureFormat = Self.currentStructureFormat
        return true
    }

    /// Copies recipe details (headnote, notes, yield, times) from another
    /// version, so a new version adapted from it doesn't silently lose them.
    /// Ingredients and instructions are not copied — they come from the new text.
    func copyDetails(from other: RecipeVersion) {
        headnote = other.headnote
        notes = other.notes
        yieldText = other.yieldText
        yieldAmount = other.yieldAmount
        yieldAmountUpper = other.yieldAmountUpper
        yieldUnit = other.yieldUnit
        prepTimeMinutes = other.prepTimeMinutes
        prepTimeText = other.prepTimeText
        cookTimeMinutes = other.cookTimeMinutes
        cookTimeText = other.cookTimeText
        additionalTimeMinutes = other.additionalTimeMinutes
        additionalTimeLabel = other.additionalTimeLabel
        additionalTimeText = other.additionalTimeText
        totalTimeMinutes = other.totalTimeMinutes
        totalTimeText = other.totalTimeText
    }
}

// MARK: - Reading structured content

extension RecipeVersion {
    /// Ingredient sections in display order.
    var sortedIngredientSections: [IngredientSection] {
        ingredientSections.sorted { $0.sortIndex < $1.sortIndex }
    }

    /// Instruction sections in display order.
    var sortedInstructionSections: [InstructionSection] {
        instructionSections.sorted { $0.sortIndex < $1.sortIndex }
    }

    /// Every ingredient, across all sections, in display order.
    var allIngredients: [Ingredient] {
        sortedIngredientSections.flatMap(\.sortedIngredients)
    }

    /// Every step, across all sections, in display order.
    var allSteps: [InstructionStep] {
        sortedInstructionSections.flatMap(\.sortedSteps)
    }

    /// The stated total time, or the sum of the known parts if no total was given.
    /// `nil` when no time is known at all.
    var effectiveTotalTimeMinutes: Int? {
        if let totalTimeMinutes { return totalTimeMinutes }
        let parts = [prepTimeMinutes, cookTimeMinutes, additionalTimeMinutes].compactMap { $0 }
        return parts.isEmpty ? nil : parts.reduce(0, +)
    }

    // The displayed yield comes from `yieldDisplay` (see RecipeYield.swift).
}

// MARK: - Formatting helpers

/// Friendly display for times stored in minutes.
nonisolated enum RecipeDuration {
    /// e.g. 45 → "45 min", 60 → "1 hr", 80 → "1 hr 20 min".
    static func format(minutes: Int) -> String {
        let minutes = max(0, minutes)
        let hours = minutes / 60
        let remainder = minutes % 60
        switch (hours, remainder) {
        case (0, _): return "\(remainder) min"
        case (_, 0): return "\(hours) hr"
        default: return "\(hours) hr \(remainder) min"
        }
    }
}

/// Friendly display for parsed amounts.
nonisolated enum RecipeQuantity {
    /// e.g. 18 → "18", 1.5 → "1.5".
    static func format(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...2)))
    }
}

// MARK: - Splitting text into sections

/// Splits ingredient or instruction text into titled groups of lines.
///
/// It only does what is safe without interpretation: one non-blank line is one
/// item, and a short "Heading:" line starts a new group. Every line ends up
/// either as an item or as a section title, so no text is dropped.
nonisolated enum RecipeTextStructurer {
    struct Group: Equatable, Sendable {
        var title: String?
        var lines: [String]
    }

    /// - Parameter explicitHeadings: Heading lines a trusted source marked as
    ///   headings (e.g. "Burger Bowls:" from a recipe card). They're kept as
    ///   sections without having to pass the `sectionTitle(in:)` guess, which is
    ///   only for free-form text. A line the user edited is no longer in this set,
    ///   so it's judged like any other line.
    static func groups(from text: String, explicitHeadings: Set<String> = []) -> [Group] {
        var groups: [Group] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            if let title = explicitTitle(in: line, explicitHeadings: explicitHeadings) ?? sectionTitle(in: line) {
                // A heading always starts its own group, even if nothing follows,
                // so the heading text is kept.
                groups.append(Group(title: title, lines: []))
            } else if groups.isEmpty {
                groups.append(Group(title: nil, lines: [line]))
            } else {
                groups[groups.count - 1].lines.append(line)
            }
        }
        return groups
    }

    /// The title for lines like "For the dough:" or "Filling:".
    /// Lines with numbers ("Bake at 350°F:") or longer text aren't treated as headings.
    static func sectionTitle(in line: String) -> String? {
        guard line.hasSuffix(":"), line.count <= 40, !line.contains(where: \.isNumber) else {
            return nil
        }
        let title = String(line.dropLast()).trimmingCharacters(in: .whitespaces)
        guard title.contains(where: \.isLetter) else { return nil }
        return title
    }

    /// The title of a heading line a trusted source provided, e.g. "Burger Bowls:" → "Burger Bowls".
    static func explicitTitle(in line: String, explicitHeadings: Set<String>) -> String? {
        guard explicitHeadings.contains(line) else { return nil }
        let title = line.trimmingCharacters(in: CharacterSet(charactersIn: ":").union(.whitespaces))
        return title.isEmpty ? nil : title
    }

    // MARK: Instruction phases

    /// One instruction step: its line exactly as written, and the text to show.
    struct StepLine: Equatable, Sendable {
        var rawText: String
        var text: String
    }

    struct StepSection: Equatable, Sendable {
        var title: String?
        var steps: [StepLine]
    }

    /// Words that start a note inside a step rather than name a phase.
    private static let notPhaseLabels: Set<String> = ["note", "notes", "tip", "tips", "warning", "optional", "important", "hint"]

    /// A short phase label at the start of a step, e.g. "For the sauce: Whisk…"
    /// → ("For the sauce", "Whisk…"). At most six words, letters only — so
    /// "Bake at 350°F: …" or a sentence that happens to contain a colon isn't one.
    static func phaseLabel(in step: String) -> (label: String, rest: String)? {
        guard let colon = step.firstIndex(of: ":") else { return nil }
        let label = step[..<colon].trimmingCharacters(in: .whitespaces)
        let rest = step[step.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        let words = label.split(separator: " ")
        guard !rest.isEmpty, (1...6).contains(words.count), label.count <= 40,
              label.allSatisfy({ $0.isLetter || $0 == " " || $0 == "'" || $0 == "’" || $0 == "-" }),
              !notPhaseLabels.contains(label.lowercased())
        else { return nil }
        return (label, rest)
    }

    /// Instruction text as titled sections of steps.
    ///
    /// Heading lines ("For the filling:") start sections as usual. When the text
    /// has no headings but two or more steps begin with a short phase label
    /// ("For the sauce: Whisk…", "Assemble: Put it together"), each label starts
    /// a section and the step shows the text after it. `rawText` always keeps the
    /// full line, label included, so nothing is lost. A single labeled step, or
    /// text with headings already, is left as it is.
    static func stepSections(from text: String, explicitHeadings: Set<String> = []) -> [StepSection] {
        let groups = groups(from: text, explicitHeadings: explicitHeadings)
        func plain(_ line: String) -> StepLine { StepLine(rawText: line, text: removingStepNumber(from: line)) }

        let hasHeadings = groups.contains { $0.title != nil }
        let lines = groups.flatMap(\.lines)
        let labeledCount = lines.filter { phaseLabel(in: removingStepNumber(from: $0)) != nil }.count
        guard !hasHeadings, labeledCount >= 2 else {
            return groups.map { StepSection(title: $0.title, steps: $0.lines.map(plain)) }
        }

        var sections: [StepSection] = []
        for line in lines {
            let unnumbered = removingStepNumber(from: line)
            if let (label, rest) = phaseLabel(in: unnumbered) {
                if sections.last?.title != label {
                    sections.append(StepSection(title: label, steps: []))
                }
                sections[sections.count - 1].steps.append(StepLine(rawText: line, text: rest))
            } else if sections.isEmpty {
                sections.append(StepSection(title: nil, steps: [plain(line)]))
            } else {
                sections[sections.count - 1].steps.append(plain(line))
            }
        }
        return sections
    }

    /// Removes a leading step number like "1.", "2)", or "Step 3:".
    /// Returns the line unchanged if removing it would leave nothing.
    static func removingStepNumber(from line: String) -> String {
        guard let match = line.firstMatch(of: #/^(step\s*\d+\s*[:.)\-–]?|\d+\s*[.)])\s*/#.ignoresCase()) else {
            return line
        }
        let rest = String(line[match.range.upperBound...])
        return rest.isEmpty ? line : rest
    }
}
