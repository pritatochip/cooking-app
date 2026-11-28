//
//  RecipeFormView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A form for editing an existing recipe. Presented as a sheet.
///
/// Changing ingredients or instructions saves a new version; changing only the
/// title, source link, yield, or times does not (yield and time corrections are
/// saved onto the current version). (New recipes are created through `AddRecipeView`
/// and `ReviewRecipeView`, so every creation method shares one save path.)
struct RecipeFormView: View {
    /// The recipe being edited.
    private let recipeToEdit: Recipe?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var sourceURL: String
    @State private var ingredients: String
    @State private var instructions: String
    @State private var details: RecipeDetailsDraft

    // Shown when ingredients/instructions changed, before saving a new version.
    @State private var isShowingVersionPrompt = false
    @State private var changeSummary = ""

    init(recipe: Recipe) {
        recipeToEdit = recipe
        // Start the fields with the recipe's current values when editing.
        _title = State(initialValue: recipe.title)
        _sourceURL = State(initialValue: recipe.displaySourceURL ?? "")
        _ingredients = State(initialValue: recipe.displayIngredients)
        _instructions = State(initialValue: recipe.displayInstructions)
        _details = State(initialValue: recipe.currentVersion?.detailsDraft ?? RecipeDetailsDraft())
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

                Section {
                    RecipeDetailsFields(details: $details)
                } header: {
                    Text("Servings & Time")
                } footer: {
                    Text("Optional. Leave Total blank to add up the times.")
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
            .navigationTitle("Edit Recipe")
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
            .alert(
                "Save as Version \(recipeToEdit?.nextVersionNumber ?? 1)?",
                isPresented: $isShowingVersionPrompt
            ) {
                TextField("What changed? (optional)", text: $changeSummary)
                Button("Save") {
                    if let recipeToEdit {
                        saveEdits(to: recipeToEdit, createVersion: true)
                    }
                    dismiss()
                }
                Button("Keep Editing", role: .cancel) {}
            } message: {
                Text("Your earlier versions and cooking history will stay as they are.")
            }
        }
    }

    /// The source URL with spaces removed, or `nil` if blank.
    private var finalURL: String? {
        let trimmed = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Called when Save is tapped.
    private func save() {
        guard let recipeToEdit else {
            dismiss()
            return
        }

        if recipeToEdit.contentDiffers(ingredients: ingredients, instructions: instructions) {
            // The recipe itself changed: ask for an optional summary first.
            changeSummary = ""
            isShowingVersionPrompt = true
        } else {
            // Only the title/source changed: no new version needed.
            saveEdits(to: recipeToEdit, createVersion: false)
            dismiss()
        }
    }

    /// Applies edits to an existing recipe.
    ///
    /// - Title and source are details *about* the recipe, so they're updated directly.
    /// - Ingredients/instructions changes are saved as a new version, leaving
    ///   every earlier version (and the cooks that used them) untouched.
    private func saveEdits(to recipe: Recipe, createVersion: Bool) {
        recipe.title = trimmedTitle

        // Only touch the source if the link actually changed, so recorded
        // provenance (creator, publication, original title) is preserved.
        if finalURL != recipe.displaySourceURL {
            recipe.sourceURL = finalURL  // legacy field, kept in sync
            if let source = recipe.source {
                source.applyURL(finalURL)
            } else {
                recipe.createSourceIfNeeded(in: modelContext, importMethod: ImportMethod.manual.rawValue)
            }
        }

        if createVersion {
            let summary = changeSummary.trimmingCharacters(in: .whitespacesAndNewlines)
            // The new version starts with the current version's details;
            // `apply` then saves only the ones edited here.
            let version = recipe.createNewVersion(
                ingredients: ingredients,
                instructions: instructions,
                changeSummary: summary.isEmpty ? nil : summary,
                in: modelContext
            )
            version.apply(details)
        } else {
            // Yield and time corrections update the current version in place.
            // (`apply` does nothing if they weren't changed.)
            if recipe.currentVersion == nil {
                recipe.createFirstVersionIfNeeded(in: modelContext)
            }
            recipe.currentVersion?.apply(details)
        }
    }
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
