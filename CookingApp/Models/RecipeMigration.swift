//
//  RecipeMigration.swift
//  CookingApp
//

import Foundation
import SwiftData

/// Upgrades recipes saved by earlier versions of the app to the
/// versions-and-sources data shape.
///
/// SwiftData automatically adds the new tables and columns (a "lightweight"
/// migration). This step fills them in: every recipe gets a Version 1 and a
/// source, and existing cooks are linked to Version 1.
///
/// It runs on every launch but is idempotent: each recipe is checked
/// individually, and a recipe that already has a version and a source is
/// left alone. So reopening the app never creates duplicates.
enum RecipeMigration {
    static func migrateLegacyRecipes(in context: ModelContext) {
        let recipes: [Recipe]
        do {
            recipes = try context.fetch(FetchDescriptor<Recipe>())
        } catch {
            print("RecipeMigration: could not fetch recipes: \(error)")
            return
        }

        var didChange = false
        for recipe in recipes {
            if recipe.createFirstVersionIfNeeded(in: context) {
                didChange = true
            }
            if recipe.createSourceIfNeeded(in: context, importMethod: "migrated") {
                didChange = true
            }
        }

        guard didChange else { return }

        // Save everything at once, so a crash mid-way leaves no half-migrated data.
        do {
            try context.save()
        } catch {
            print("RecipeMigration: could not save: \(error)")
        }
    }
}
