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

    init() {
        do {
            modelContainer = try ModelContainer(
                for: Recipe.self, Cook.self, RecipeVersion.self, RecipeSource.self, Dish.self
            )
        } catch {
            fatalError("Could not create the SwiftData container: \(error)")
        }

        // Fill in versions, sources, and dishes for recipes saved before they existed.
        // Runs before any screen appears, and does nothing if already done.
        RecipeMigration.migrateLegacyRecipes(in: modelContainer.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        // Makes the storage available to every view through the environment.
        .modelContainer(modelContainer)
    }
}
