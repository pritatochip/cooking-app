//
//  RecipeVersion.swift
//  CookingApp
//

import Foundation
import SwiftData

/// One snapshot of a recipe's ingredients and instructions.
///
/// A recipe can have many versions (e.g. "Version 2: less sugar"). Versions
/// also form a family tree through `parentVersion`, so a version can record
/// which version it was adapted from — even, in the future, a version that
/// belongs to a different recipe or a different person.
@Model
final class RecipeVersion {
    var id: UUID

    /// The recipe this version belongs to.
    var recipe: Recipe?

    /// A human-friendly number like 1, 2, 3. This is only a label —
    /// the recipe's `currentVersion` decides which version is the primary one.
    var versionNumber: Int

    var ingredients: String
    var instructions: String
    var createdAt: Date

    /// A short description of what changed, e.g. "Less sugar, more vanilla."
    var changeSummary: String?

    /// The version this one was adapted from, if any.
    /// This is NOT limited to the same recipe, so lineage can later cross
    /// recipes and users (e.g. "adapted from a friend's version").
    var parentVersion: RecipeVersion?

    /// Versions that were adapted from this one (the reverse of `parentVersion`).
    /// If this version is deleted, those versions simply lose their parent link.
    @Relationship(deleteRule: .nullify, inverse: \RecipeVersion.parentVersion)
    var derivedVersions: [RecipeVersion] = []

    /// Cooks that followed this version.
    /// Deleting a version does not delete cooks; they just lose the version link.
    @Relationship(deleteRule: .nullify, inverse: \Cook.recipeVersion)
    var cooks: [Cook] = []

    /// The recipe that uses this as its current (primary) version, if any.
    /// This is the reverse side of `Recipe.currentVersion`.
    var currentVersionOf: Recipe?

    /// Whether this version already has exactly this ingredients/instructions text.
    /// Leading/trailing whitespace is ignored so a stray newline doesn't count as a change.
    func hasSameContent(ingredients: String, instructions: String) -> Bool {
        func clean(_ text: String) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return clean(ingredients) == clean(self.ingredients)
            && clean(instructions) == clean(self.instructions)
    }

    init(
        id: UUID = UUID(),
        versionNumber: Int,
        ingredients: String,
        instructions: String,
        createdAt: Date = .now,
        changeSummary: String? = nil
    ) {
        self.id = id
        self.versionNumber = versionNumber
        self.ingredients = ingredients
        self.instructions = instructions
        self.createdAt = createdAt
        self.changeSummary = changeSummary
    }
}
