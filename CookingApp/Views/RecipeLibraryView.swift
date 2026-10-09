//
//  RecipeLibraryView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// The main screen: a list of every saved recipe, newest first.
struct RecipeLibraryView: View {
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @State private var isShowingAddRecipe = false

    var body: some View {
        NavigationStack {
            Group {
                if recipes.isEmpty {
                    ContentUnavailableView(
                        "No recipes yet",
                        systemImage: "book.closed",
                        description: Text("Tap + to add your first recipe.")
                    )
                } else {
                    List(recipes) { recipe in
                        RecipeRow(recipe: recipe)
                    }
                }
            }
            .navigationTitle("My Recipes")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Recipe", systemImage: "plus") {
                        isShowingAddRecipe = true
                    }
                }
            }
            .sheet(isPresented: $isShowingAddRecipe) {
                AddRecipeView()
            }
        }
    }
}

/// A single row showing a recipe's title and how many times it's been cooked.
private struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(recipe.title)
                .font(.headline)
            Text(cookedText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    private var cookedText: String {
        let count = recipe.cooks.count
        return count == 1 ? "Cooked 1 time" : "Cooked \(count) times"
    }
}

#Preview("With Recipes") {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    container.mainContext.insert(Recipe(title: "Spaghetti Carbonara"))
    container.mainContext.insert(Recipe(title: "Chicken Tikka Masala"))
    return RecipeLibraryView()
        .modelContainer(container)
}

#Preview("Empty") {
    RecipeLibraryView()
        .modelContainer(for: [Recipe.self, Cook.self], inMemory: true)
}
