//
//  Cook.swift
//  CookingApp
//

import Foundation
import SwiftData

/// A single time the user cooked a recipe.
@Model
final class Cook {
    var id: UUID
    var recipe: Recipe?

    /// The exact version of the recipe that was followed for this cook.
    /// Optional so older cooks (and future edge cases) can exist without one.
    var recipeVersion: RecipeVersion?

    var date: Date
    var rating: Double
    var notes: String
    var wouldMakeAgain: Bool

    /// One-off changes made only during this cook, e.g.
    /// "Used less sugar and baked two minutes longer."
    /// These do NOT change the recipe itself.
    var adjustments: String?

    /// The filename of this cook's photo inside the app's local photo folder.
    /// Only the name is stored here — the image itself lives on disk (see `PhotoStorage`).
    var photoFilename: String?

    init(
        id: UUID = UUID(),
        recipe: Recipe? = nil,
        recipeVersion: RecipeVersion? = nil,
        date: Date = .now,
        rating: Double = 0,
        notes: String = "",
        wouldMakeAgain: Bool = false,
        adjustments: String? = nil,
        photoFilename: String? = nil
    ) {
        self.id = id
        self.recipe = recipe
        self.recipeVersion = recipeVersion
        self.date = date
        self.rating = rating
        self.notes = notes
        self.wouldMakeAgain = wouldMakeAgain
        self.adjustments = adjustments
        self.photoFilename = photoFilename
    }
}
