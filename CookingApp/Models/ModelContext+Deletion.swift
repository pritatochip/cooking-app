//
//  ModelContext+Deletion.swift
//  CookingApp
//

import Foundation
import SwiftData

/// Deletion helpers that also clean up photo files on disk.
///
/// Always delete recipes and cooks through these methods instead of calling
/// `modelContext.delete(_:)` directly, so no orphaned photos are left behind.
extension ModelContext {
    /// Deletes a cook and its photo file (if it has one).
    func deleteCook(_ cook: Cook) {
        let photoFilename = cook.photoFilename

        delete(cook)
        try? save()

        // Remove the file only after the database change is saved.
        if let photoFilename {
            PhotoStorage.delete(filename: photoFilename)
        }
    }

    /// Deletes a recipe, all of its cooks, and all of their photo files.
    func deleteRecipe(_ recipe: Recipe) {
        // Collect the filenames first — once the recipe is deleted,
        // its cooks are gone too (cascade delete rule).
        let photoFilenames = recipe.cooks.compactMap(\.photoFilename)

        delete(recipe)
        try? save()

        for filename in photoFilenames {
            PhotoStorage.delete(filename: filename)
        }
    }
}
