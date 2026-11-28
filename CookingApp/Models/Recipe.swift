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
    var createdAt: Date

    // MARK: Legacy fields
    // These were the original home of a recipe's content. The real content now
    // lives in `currentVersion` and `source`. They are kept in sync as a safety
    // fallback and will be removed in a later milestone.
    var sourceURL: String?
    var ingredients: String
    var instructions: String

    // MARK: Relationships

    /// Every time this recipe has been cooked.
    /// Deleting a recipe also deletes all of its cooks (cascade).
    @Relationship(deleteRule: .cascade, inverse: \Cook.recipe)
    var cooks: [Cook] = []

    /// Every version of this recipe. Deleted along with the recipe.
    @Relationship(deleteRule: .cascade, inverse: \RecipeVersion.recipe)
    var versions: [RecipeVersion] = []

    /// The version the user considers their primary recipe.
    /// This is chosen explicitly — it is not necessarily the highest version number.
    @Relationship(deleteRule: .nullify, inverse: \RecipeVersion.currentVersionOf)
    var currentVersion: RecipeVersion?

    /// Where this recipe came from. Deleted along with the recipe.
    @Relationship(deleteRule: .cascade, inverse: \RecipeSource.recipe)
    var source: RecipeSource?

    /// The general food this recipe makes. Several recipes can share one dish.
    var dish: Dish?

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

extension Recipe {
    /// The ingredients to show: from the current version, or the legacy field as a fallback.
    var displayIngredients: String {
        currentVersion?.ingredients ?? ingredients
    }

    /// The instructions to show: from the current version, or the legacy field as a fallback.
    var displayInstructions: String {
        currentVersion?.instructions ?? instructions
    }

    /// The source URL to show: from the source, or the legacy field as a fallback.
    var displaySourceURL: String? {
        source?.originalURL ?? sourceURL
    }

    /// Every version, newest first.
    var versionsNewestFirst: [RecipeVersion] {
        versions.sorted {
            ($0.createdAt, $0.versionNumber) > ($1.createdAt, $1.versionNumber)
        }
    }

    /// Whether the given ingredients/instructions differ from what the recipe currently shows.
    /// Leading/trailing whitespace is ignored so a stray newline doesn't create a version.
    func contentDiffers(ingredients: String, instructions: String) -> Bool {
        func clean(_ text: String) -> String {
            text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return clean(ingredients) != clean(displayIngredients)
            || clean(instructions) != clean(displayInstructions)
    }

    /// The number the next new version will get.
    /// Based on the highest existing number (not the current version's number),
    /// so switching back to an old version never causes a duplicate number.
    var nextVersionNumber: Int {
        (versions.map(\.versionNumber).max() ?? 0) + 1
    }

    /// Saves new content as a brand-new version, adapted from the current version,
    /// and makes it current. Earlier versions are never modified.
    @discardableResult
    func createNewVersion(
        ingredients: String,
        instructions: String,
        changeSummary: String?,
        in context: ModelContext
    ) -> RecipeVersion {
        createNewVersion(
            basedOn: currentVersion,
            ingredients: ingredients,
            instructions: instructions,
            changeSummary: changeSummary,
            in: context
        )
    }

    /// Saves new content as a brand-new version adapted from a specific version
    /// (which may not be the current one), and makes it current.
    /// Earlier versions are never modified.
    @discardableResult
    func createNewVersion(
        basedOn parent: RecipeVersion?,
        ingredients: String,
        instructions: String,
        changeSummary: String?,
        in context: ModelContext
    ) -> RecipeVersion {
        let version = RecipeVersion(
            versionNumber: nextVersionNumber,
            ingredients: ingredients,
            instructions: instructions,
            changeSummary: changeSummary
        )
        context.insert(version)
        version.recipe = self
        version.parentVersion = parent
        // Keep the headnote, yield, times, and notes of the version it was adapted from.
        if let parent {
            version.copyDetails(from: parent)
        }
        version.buildStructureFromTextIfNeeded(in: context)
        makeCurrent(version)
        return version
    }

    /// Makes an existing version the active recipe. No versions are deleted or renumbered.
    func makeCurrent(_ version: RecipeVersion) {
        currentVersion = version
        // Keep the legacy fields mirroring the current version as a safety fallback.
        ingredients = version.ingredients
        instructions = version.instructions
    }

    /// If this recipe has no dish yet, creates one named after the recipe.
    /// Also gives any of its cooks without a dish this recipe's dish.
    ///
    /// Always creates a *new* dish rather than matching by name, so separate
    /// existing recipes are never merged automatically.
    /// Safe to call repeatedly. Returns `true` if anything changed.
    @discardableResult
    func createDishIfNeeded(in context: ModelContext) -> Bool {
        var changed = false
        let recipeDish: Dish
        if let dish {
            recipeDish = dish
        } else {
            recipeDish = Dish(name: Dish.cleanedName(title), createdAt: createdAt)
            context.insert(recipeDish)
            dish = recipeDish
            changed = true
        }

        for cook in cooks where cook.dish == nil {
            cook.dish = recipeDish
            changed = true
        }
        return changed
    }

    /// If this recipe has no versions yet, creates Version 1 from the legacy
    /// ingredients/instructions and makes it the current version.
    /// Also links any version-less cooks to that new version.
    ///
    /// Safe to call repeatedly — it does nothing once a version exists.
    /// Returns `true` if anything changed.
    /// - Parameter explicitHeadings: Section heading lines a trusted import source
    ///   provided (see `RecipeTextStructurer.groups(from:explicitHeadings:)`).
    @discardableResult
    func createFirstVersionIfNeeded(in context: ModelContext, explicitHeadings: Set<String> = []) -> Bool {
        guard versions.isEmpty else {
            // Repair case: versions exist but none is marked current.
            // Pick the newest one so the recipe still has a primary version.
            if currentVersion == nil, let newest = versions.max(by: { $0.createdAt < $1.createdAt }) {
                currentVersion = newest
                return true
            }
            return false
        }

        let version = RecipeVersion(
            versionNumber: 1,
            ingredients: ingredients,
            instructions: instructions,
            createdAt: createdAt
        )
        context.insert(version)
        version.recipe = self
        version.buildStructureFromTextIfNeeded(in: context, explicitHeadings: explicitHeadings)
        currentVersion = version

        for cook in cooks where cook.recipeVersion == nil {
            cook.recipeVersion = version
        }
        return true
    }

    /// If this recipe has no source yet, creates one: a website source if it
    /// has a legacy `sourceURL`, otherwise an "original recipe" source.
    ///
    /// Safe to call repeatedly — it does nothing once a source exists.
    /// Returns `true` if anything changed.
    @discardableResult
    func createSourceIfNeeded(in context: ModelContext, importMethod: String) -> Bool {
        guard source == nil else { return false }

        let newSource: RecipeSource
        if let url = sourceURL, !url.isEmpty {
            newSource = RecipeSource(
                sourceType: .website,
                sourceName: RecipeSource.displayHost(for: url),
                originalTitle: title,
                originalURL: url,
                importedAt: createdAt,
                importMethod: importMethod
            )
        } else {
            newSource = RecipeSource(
                sourceType: .original,
                importedAt: createdAt,
                importMethod: importMethod
            )
        }
        context.insert(newSource)
        source = newSource
        return true
    }
}
