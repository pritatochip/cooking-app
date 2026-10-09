//
//  Dish.swift
//  CookingApp
//

import Foundation
import SwiftData

/// The general identity of a food, like "Mapo Tofu" or "Ground Beef & Rice".
///
/// A dish is NOT a recipe. You can log a dish without any recipe, and one dish
/// can have several recipes (e.g. two different Mapo Tofu recipes).
@Model
final class Dish {
    var id: UUID
    var name: String
    var createdAt: Date

    /// Recipes for this dish. Deleting a dish doesn't delete its recipes.
    @Relationship(deleteRule: .nullify, inverse: \Recipe.dish)
    var recipes: [Recipe] = []

    /// Every time this dish was made, with or without a recipe.
    /// Deleting a dish doesn't delete cooks.
    @Relationship(deleteRule: .nullify, inverse: \Cook.dish)
    var cooks: [Cook] = []

    init(id: UUID = UUID(), name: String, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

extension Dish {
    /// Tidies a typed name for display: trims the ends and collapses repeated spaces.
    /// "  Mapo   Tofu " → "Mapo Tofu"
    static func cleanedName(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The form used to compare names: cleaned and lowercased.
    /// "Mapo  TOFU" and "mapo tofu" both become "mapo tofu".
    static func matchKey(for name: String) -> String {
        cleanedName(name).lowercased()
    }

    /// Returns the existing dish with the same name (ignoring case and extra spaces),
    /// or creates a new one. This is an exact match only — no fuzzy guessing.
    static func findOrCreate(named name: String, in context: ModelContext) -> Dish {
        let key = matchKey(for: name)
        // A personal app has a small number of dishes, so checking them in memory is fine.
        let existing = (try? context.fetch(FetchDescriptor<Dish>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        if let match = existing.first(where: { matchKey(for: $0.name) == key }) {
            return match
        }

        let dish = Dish(name: cleanedName(name))
        context.insert(dish)
        return dish
    }
}
