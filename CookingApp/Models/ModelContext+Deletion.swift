//
//  ModelContext+Deletion.swift
//  CookingApp
//

import Foundation
import SwiftData

/// Deletion helpers that also clean up photo files on disk and unused dishes.
///
/// Always delete recipes and cooks through these methods instead of calling
/// `modelContext.delete(_:)` directly, so no orphaned photos are left behind.
extension ModelContext {
    /// Deletes a cook and its photo file (if it has one).
    func deleteCook(_ cook: Cook) {
        let photoFilename = cook.photoFilename
        let dish = cook.dish

        delete(cook)
        try? save()

        // Remove the file only after the database change is saved.
        if let photoFilename {
            PhotoStorage.delete(filename: photoFilename)
        }
        deleteDishIfUnused(dish)
    }

    /// Deletes a recipe, all of its cooks, and all of their photo files.
    func deleteRecipe(_ recipe: Recipe) {
        // Collect the filenames first — once the recipe is deleted,
        // its cooks are gone too (cascade delete rule).
        let photoFilenames = recipe.cooks.compactMap(\.photoFilename)
        let dish = recipe.dish

        delete(recipe)
        try? save()

        for filename in photoFilenames {
            PhotoStorage.delete(filename: filename)
        }
        deleteDishIfUnused(dish)
    }

    /// Deletes a dish once nothing (no recipe and no cook) refers to it anymore,
    /// so invisible empty dishes don't pile up.
    func deleteDishIfUnused(_ dish: Dish?) {
        guard let dish, dish.recipes.isEmpty, dish.cooks.isEmpty else { return }
        delete(dish)
        try? save()
    }
}
