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
/// migration). This step fills them in: every recipe gets a Version 1, a
/// source, and a dish, existing cooks are linked to Version 1 and the dish,
/// and each cook's old text fields are combined into its single note.
///
/// It also builds structured ingredient and instruction sections for every
/// version from its text, conservatively (one line → one item), keeping the text.
///
/// It runs on every launch but is idempotent: each recipe and cook is checked
/// individually, and anything already upgraded is left alone. So reopening
/// the app never creates duplicates or re-appends text.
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

        // Copy old caption / notes / adjustments text into each cook's single note.
        // Covers every cook, including casual ones with no recipe.
        let cooks = (try? context.fetch(FetchDescriptor<Cook>())) ?? []
        for cook in cooks where cook.migrateLegacyTextIfNeeded() {
            didChange = true
        }

        for recipe in recipes {
            if recipe.createFirstVersionIfNeeded(in: context) {
                didChange = true
            }
            if recipe.createSourceIfNeeded(in: context, importMethod: "migrated") {
                didChange = true
            }
            if recipe.createDishIfNeeded(in: context) {
                didChange = true
            }
        }

        // Build structured ingredient/instruction sections for every version saved
        // before they existed (all versions, not just current ones, so history is
        // structured too). The original text fields are left untouched. Versions
        // created just above were already structured, and each version is marked
        // once done, so this never duplicates sections.
        let versions = (try? context.fetch(FetchDescriptor<RecipeVersion>())) ?? []
        for version in versions where version.buildStructureFromTextIfNeeded(in: context) {
            didChange = true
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
