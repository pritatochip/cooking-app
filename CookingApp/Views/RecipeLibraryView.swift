//
//  RecipeLibraryView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Recipes: the user's personal cookbook, newest first, with search.
struct RecipeLibraryView: View {
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @State private var isShowingAddRecipe = false
    @State private var searchText = ""
    /// The navigation stack, so a newly added recipe can be opened right away.
    @State private var path: [Recipe] = []

    /// Recipes matching the search, by title, dish, source, or ingredient.
    private var filteredRecipes: [Recipe] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return recipes }
        return recipes.filter { recipe in
            [recipe.title, recipe.dish?.name, recipe.attributionText, recipe.displayIngredients]
                .compactMap { $0 }
                .contains { $0.localizedStandardContains(query) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if recipes.isEmpty {
                    ContentUnavailableView {
                        Label("No recipes yet", systemImage: "book.closed")
                    } description: {
                        Text("Tap + to add your first recipe.")
                    } actions: {
                        Button("Add Recipe") {
                            isShowingAddRecipe = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if filteredRecipes.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    List(filteredRecipes) { recipe in
                        NavigationLink(value: recipe) {
                            RecipeRow(recipe: recipe)
                        }
                        .listRowInsets(EdgeInsets(top: 10, leading: 20, bottom: 10, trailing: 20))
                        // Let the screen background show behind rows (white in light mode, as before).
                        .listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                }
            }
            .appScreenBackground()
            .navigationTitle("Recipes")
            .searchable(text: $searchText, prompt: "Search recipes or ingredients")
            .navigationDestination(for: Recipe.self) { recipe in
                RecipeDetailView(recipe: recipe)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add Recipe", systemImage: "plus") {
                        isShowingAddRecipe = true
                    }
                }
            }
            .sheet(isPresented: $isShowingAddRecipe) {
                AddRecipeView { recipe in
                    // Open the recipe that was just added.
                    path = [recipe]
                }
            }
        }
    }
}

/// One recipe in the Recipes list: a picture, the title, and a few quiet details.
private struct RecipeRow: View {
    let recipe: Recipe

    /// Scales the thumbnail with the user's text size.
    @ScaledMetric(relativeTo: .headline) private var thumbnailSize: CGFloat = 76

    var body: some View {
        HStack(spacing: 16) {
            RecipeThumbnail(recipe: recipe)
                .frame(width: thumbnailSize, height: thumbnailSize)

            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title)
                    .font(.appTitle3)
                    .lineLimit(2)

                SourceAttributionView(recipe: recipe, isLinked: false)
                    .lineLimit(1)

                let details = [recipe.cookedCountText, recipe.versionLabel].compactMap { $0 }
                if !details.isEmpty {
                    Text(details.joined(separator: " · "))
                        .font(.appSubheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

#Preview("With Recipes") {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = container.mainContext
    for title in ["Spaghetti Carbonara", "Chicken Tikka Masala", "Apple Cider Cookies"] {
        let recipe = Recipe(title: title)
        context.insert(recipe)
        recipe.createSourceIfNeeded(in: context, importMethod: "manual")
    }
    return RecipeLibraryView()
        .modelContainer(container)
}

#Preview("Empty") {
    RecipeLibraryView()
        .modelContainer(for: [Recipe.self, Cook.self], inMemory: true)
}
