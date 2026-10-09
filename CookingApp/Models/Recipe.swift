//
//  Recipe.swift
//  CookingApp
//

import Foundation
import SwiftData

/// A recipe saved in the user's personal library.
@Model
final class Recipe {
    var id: UUID
    var title: String
    var sourceURL: String?
    var ingredients: String
    var instructions: String
    var createdAt: Date

    /// Every time this recipe has been cooked.
    /// Deleting a recipe also deletes all of its cooks (cascade).
    @Relationship(deleteRule: .cascade, inverse: \Cook.recipe)
    var cooks: [Cook] = []

    init(
        id: UUID = UUID(),
        title: String,
        sourceURL: String? = nil,
        ingredients: String = "",
        instructions: String = "",
        createdAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.sourceURL = sourceURL
        self.ingredients = ingredients
        self.instructions = instructions
        self.createdAt = createdAt
    }
}
