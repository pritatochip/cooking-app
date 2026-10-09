//
//  RecipeFormView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A form for creating a new recipe or editing an existing one. Presented as a sheet.
///
/// - `RecipeFormView()` adds a new recipe.
/// - `RecipeFormView(recipe: someRecipe)` edits that recipe in place.
struct RecipeFormView: View {
    /// The recipe being edited, or `nil` when adding a new one.
    private let recipeToEdit: Recipe?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var sourceURL: String
    @State private var ingredients: String
    @State private var instructions: String

    init(recipe: Recipe? = nil) {
        recipeToEdit = recipe
        // Start the fields with the recipe's current values when editing.
        _title = State(initialValue: recipe?.title ?? "")
        _sourceURL = State(initialValue: recipe?.sourceURL ?? "")
        _ingredients = State(initialValue: recipe?.ingredients ?? "")
        _instructions = State(initialValue: recipe?.instructions ?? "")
    }

    /// The title with surrounding spaces removed, so "   " counts as empty.
    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Recipe") {
                    TextField("Title", text: $title)
                    TextField("Source URL (optional)", text: $sourceURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }

                Section("Ingredients") {
                    TextEditor(text: $ingredients)
                        .frame(minHeight: 120)
                }

                Section("Instructions") {
                    TextEditor(text: $instructions)
                        .frame(minHeight: 160)
                }
            }
            .navigationTitle(recipeToEdit == nil ? "New Recipe" : "Edit Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                    .disabled(trimmedTitle.isEmpty)
                }
            }
        }
    }

    /// Updates the existing recipe, or inserts a new one, then closes the sheet.
    private func save() {
        let trimmedURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalURL = trimmedURL.isEmpty ? nil : trimmedURL

        if let recipeToEdit {
            // Editing: change the existing recipe's properties. SwiftData saves them.
            recipeToEdit.title = trimmedTitle
            recipeToEdit.sourceURL = finalURL
            recipeToEdit.ingredients = ingredients
            recipeToEdit.instructions = instructions
        } else {
            let recipe = Recipe(
                title: trimmedTitle,
                sourceURL: finalURL,
                ingredients: ingredients,
                instructions: instructions
            )
            modelContext.insert(recipe)
        }
        dismiss()
    }
}

#Preview("Add") {
    RecipeFormView()
        .modelContainer(for: [Recipe.self, Cook.self], inMemory: true)
}

#Preview("Edit") {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(title: "Spaghetti Carbonara", ingredients: "Spaghetti\nEggs")
    container.mainContext.insert(recipe)
    return RecipeFormView(recipe: recipe)
        .modelContainer(container)
}
