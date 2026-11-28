//
//  CookingAppApp.swift
//  CookingApp
//
//  Created by Priscilla Jia on 10/9/26.
//

import SwiftUI
import SwiftData

@main
struct CookingAppApp: App {
    /// SwiftData storage for all of our models.
    let modelContainer: ModelContainer

    /// The Light/Dark/System choice from Settings, saved in UserDefaults.
    @AppStorage(AppAppearance.storageKey) private var appearance: AppAppearance = .system

    init() {
        do {
            modelContainer = try ModelContainer(
                for: Recipe.self, Cook.self, RecipeVersion.self, RecipeSource.self, Dish.self,
                IngredientSection.self, Ingredient.self, InstructionSection.self, InstructionStep.self
            )
        } catch {
            fatalError("Could not create the SwiftData container: \(error)")
        }

        // Fill in versions, sources, dishes, and structured ingredients/steps
        // for recipes saved before they existed.
        // Runs before any screen appears, and does nothing if already done.
        RecipeMigration.migrateLegacyRecipes(in: modelContainer.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Applied at the top so every screen and sheet follows it.
                // `nil` (System) follows the iPhone's own setting.
                .preferredColorScheme(appearance.colorScheme)
        }
        // Makes the storage available to every view through the environment.
        .modelContainer(modelContainer)
    }
}
