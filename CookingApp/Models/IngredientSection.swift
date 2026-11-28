//
//  IngredientSection.swift
//  CookingApp
//

import Foundation
import SwiftData

/// A group of ingredients within a recipe version, e.g. "Dough", "Filling", or "Sauce".
///
/// Every version has at least one section when it has ingredients. A recipe
/// without groups has a single section with no title.
@Model
final class IngredientSection {
    var id: UUID

    /// The section's position within its version (0, 1, 2…).
    /// SwiftData doesn't keep array order, so always sort by this.
    var sortIndex: Int

    /// An optional heading, e.g. "For the dough". `nil` for an untitled group.
    var title: String?

    /// The version this section belongs to.
    var version: RecipeVersion?

    /// The ingredients in this section. Deleted along with the section.
    @Relationship(deleteRule: .cascade, inverse: \Ingredient.section)
    var ingredients: [Ingredient] = []

    init(id: UUID = UUID(), sortIndex: Int, title: String? = nil) {
        self.id = id
        self.sortIndex = sortIndex
        self.title = title
    }

    /// The ingredients in display order.
    var sortedIngredients: [Ingredient] {
        ingredients.sorted { $0.sortIndex < $1.sortIndex }
    }
}

/// One ingredient line, e.g. "2–3 Tbsp unsalted butter, softened".
///
/// `rawText` is always the line exactly as it was written or imported, and is
/// never overwritten by parsing. The other fields are optional parsed values
/// that may be filled in later; when they are `nil`, the ingredient simply
/// hasn't been parsed and `rawText` is the whole truth.
@Model
final class Ingredient {
    var id: UUID

    /// The ingredient's position within its section (0, 1, 2…).
    var sortIndex: Int

    /// The original line, e.g. "2–3 Tbsp unsalted butter, softened".
    var rawText: String

    /// The parsed amount, e.g. 2 (or 0.5 for "½").
    var quantity: Double?
    /// The upper end of a range, e.g. 3 for "2–3". `nil` when not a range.
    var quantityUpper: Double?
    /// The amount exactly as written, e.g. "2–3" or "1 ½".
    var quantityText: String?

    /// The unit exactly as written, e.g. "Tbsp".
    var unitText: String?
    /// A standard name for the unit, e.g. "tablespoon", for scaling and conversion.
    var normalizedUnit: String?

    /// The ingredient itself, e.g. "unsalted butter". `nil` until parsed.
    var name: String?

    /// How it's prepared or other line-level notes,
    /// e.g. "softened", "divided", "finely chopped", "plus more for serving".
    var preparation: String?

    /// The section this ingredient belongs to.
    var section: IngredientSection?

    init(
        id: UUID = UUID(),
        sortIndex: Int,
        rawText: String,
        quantity: Double? = nil,
        quantityUpper: Double? = nil,
        quantityText: String? = nil,
        unitText: String? = nil,
        normalizedUnit: String? = nil,
        name: String? = nil,
        preparation: String? = nil
    ) {
        self.id = id
        self.sortIndex = sortIndex
        self.rawText = rawText
        self.quantity = quantity
        self.quantityUpper = quantityUpper
        self.quantityText = quantityText
        self.unitText = unitText
        self.normalizedUnit = normalizedUnit
        self.name = name
        self.preparation = preparation
    }

    /// Whether any structured value has been parsed out of `rawText`.
    var isParsed: Bool {
        name != nil || quantity != nil || unitText != nil
    }

    /// Whether any structured field at all has a value.
    var hasAnyParsedValue: Bool {
        quantity != nil || quantityUpper != nil || quantityText != nil || unitText != nil
            || normalizedUnit != nil || name != nil || preparation != nil
    }

    /// Fills structured fields from a parse of `rawText`. `rawText` itself is never changed.
    func applyParsedValues(_ parsed: IngredientParser.Parsed) {
        quantity = parsed.quantity
        quantityUpper = parsed.quantityUpper
        quantityText = parsed.quantityText
        unitText = parsed.unitText
        normalizedUnit = parsed.normalizedUnit
        name = parsed.name
        preparation = parsed.preparation
    }

    /// The best name to show: the parsed name, or the original line.
    var displayName: String {
        name ?? rawText
    }
}
