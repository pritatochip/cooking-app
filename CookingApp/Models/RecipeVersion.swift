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

    // MARK: Source text
    // The ingredients and instructions exactly as the user typed or reviewed them.
    // These are the source of truth: the structured sections below are built
    // from them and never replace them.
    var ingredients: String
    var instructions: String
    var createdAt: Date

    // MARK: Details
    // Every detail is optional — recipes can be incomplete.
    // New properties must stay optional or have a default value so SwiftData
    // can upgrade existing stores automatically.

    /// The description or headnote that introduces the recipe.
    var headnote: String?

    /// Recipe-level notes (tips, storage, substitutions), kept separate from
    /// ingredient preparation notes and from the steps.
    var notes: String?

    /// The yield exactly as written, e.g. "Makes 18 cookies" or "Serves 4–6".
    var yieldText: String?
    /// The parsed yield amount, e.g. 18, or 4 for "4–6".
    var yieldAmount: Double?
    /// The upper end of a yield range, e.g. 6 for "4–6".
    var yieldAmountUpper: Double?
    /// What the yield counts, e.g. "cookies" or "servings".
    var yieldUnit: String?

    // Times are stored in whole minutes so they can be added and compared.
    // The `…Text` fields keep the original wording, e.g. "1 hour 20 minutes".
    var prepTimeMinutes: Int?
    var prepTimeText: String?
    var cookTimeMinutes: Int?
    var cookTimeText: String?
    /// Extra time such as chilling, resting, or rising.
    var additionalTimeMinutes: Int?
    /// What the extra time is for, e.g. "Chill" or "Rest".
    var additionalTimeLabel: String?
    var additionalTimeText: String?
    /// The total time as stated by the source. May differ from the sum of the
    /// parts, so it's stored separately — see `effectiveTotalTimeMinutes`.
    var totalTimeMinutes: Int?
    var totalTimeText: String?

    // MARK: Structured content

    /// Ingredient groups such as "Dough" and "Filling". Deleted with the version.
    @Relationship(deleteRule: .cascade, inverse: \IngredientSection.version)
    var ingredientSections: [IngredientSection] = []

    /// Step groups. Deleted with the version.
    @Relationship(deleteRule: .cascade, inverse: \InstructionSection.version)
    var instructionSections: [InstructionSection] = []

    /// Which format the structured content was built with. `0` means it hasn't
    /// been built yet (a version saved before structured recipes existed).
    /// Used to make the migration run exactly once per version.
    var structureFormat: Int = 0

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
