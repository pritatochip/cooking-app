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
    static let currentStructureFormat = 1

    /// Builds ingredient and instruction sections from this version's text,
    /// if that hasn't been done yet.
    ///
    /// Conservative on purpose: each non-blank line becomes one ingredient or
    /// step with its text kept as-is, and a short line ending in ":" (like
    /// "For the dough:") starts a new titled section. Quantities, units, and
    /// names are *not* parsed here.
    ///
    /// Idempotent: it does nothing once `structureFormat` is current, and it
    /// never adds sections to a version that already has some, so it can't
    /// create duplicates. Returns `true` if anything changed.
    @discardableResult
    func buildStructureFromTextIfNeeded(in context: ModelContext) -> Bool {
        guard structureFormat < Self.currentStructureFormat else { return false }

        if ingredientSections.isEmpty {
            for (sectionIndex, group) in RecipeTextStructurer.groups(from: ingredients).enumerated() {
                let section = IngredientSection(sortIndex: sectionIndex, title: group.title)
                context.insert(section)
                section.version = self
                for (lineIndex, line) in group.lines.enumerated() {
                    let ingredient = Ingredient(sortIndex: lineIndex, rawText: line)
                    context.insert(ingredient)
                    ingredient.section = section
                }
            }
        }

        if instructionSections.isEmpty {
            for (sectionIndex, group) in RecipeTextStructurer.groups(from: instructions).enumerated() {
                let section = InstructionSection(sortIndex: sectionIndex, title: group.title)
                context.insert(section)
                section.version = self
                for (lineIndex, line) in group.lines.enumerated() {
                    let step = InstructionStep(
                        sortIndex: lineIndex,
                        rawText: line,
                        text: RecipeTextStructurer.removingStepNumber(from: line)
                    )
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

    static func groups(from text: String) -> [Group] {
        var groups: [Group] = []
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }

            if let title = sectionTitle(in: line) {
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
