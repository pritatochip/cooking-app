//
//  NewVersionFromCookView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Lets the user turn the changes they made during a cook into a new version of the recipe.
///
/// The editor starts from the exact version that was cooked (not necessarily the
/// current one), shows the cook's notes as a reference, and the user edits the
/// recipe text by hand. Nothing is rewritten automatically.
struct NewVersionFromCookView: View {
    let cook: Cook

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var ingredients: String
    @State private var instructions: String
    @State private var changeSummary: String
    @State private var isShowingNoChangesAlert = false

    init(cook: Cook) {
        self.cook = cook
        // Start from the version that was actually used for this cook.
        _ingredients = State(initialValue: cook.recipeVersion?.ingredients ?? "")
        _instructions = State(initialValue: cook.recipeVersion?.instructions ?? "")
        // The cook's notes usually make a good starting summary; the user can change it.
        _changeSummary = State(initialValue: cook.adjustments ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if let adjustments = cook.adjustments {
                    Section {
                        Text(adjustments)
                            .italic()
                    } header: {
                        Text("Changes from this cook")
                    } footer: {
                        Text("Edit the recipe below to keep the changes you liked.")
                    }
                }

                Section("Ingredients") {
                    TextEditor(text: $ingredients)
                        .frame(minHeight: 120)
                }

                Section("Instructions") {
                    TextEditor(text: $instructions)
                        .frame(minHeight: 160)
                }

                Section {
                    TextField("What changed? (optional)", text: $changeSummary, axis: .vertical)
                        .lineLimit(1...3)
                } header: {
                    Text("What changed?")
                } footer: {
                    if let based = cook.recipeVersion {
                        Text("Based on Version \(based.versionNumber), the one you cooked. Your earlier versions and cooking history will stay as they are.")
                    }
                }
            }
            .navigationTitle("Update My Recipe")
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
                }
            }
            .alert("No recipe changes to save", isPresented: $isShowingNoChangesAlert) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("The ingredients and instructions are the same as the version you cooked. Edit them to include the changes you want to keep.")
            }
        }
    }

    /// Creates a new version based on the cooked version, unless nothing changed.
    private func save() {
        guard let recipe = cook.recipe, let parent = cook.recipeVersion else {
            dismiss()
            return
        }

        if parent.hasSameContent(ingredients: ingredients, instructions: instructions) {
            isShowingNoChangesAlert = true
            return
        }

        let summary = changeSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.createNewVersion(
            basedOn: parent,
            ingredients: ingredients,
            instructions: instructions,
            changeSummary: summary.isEmpty ? nil : summary,
            in: modelContext
        )
        dismiss()
    }
}

extension Cook {
    /// Whether this cook's adjustments can be turned into a new recipe version.
    var canBecomeRecipeVersion: Bool {
        adjustments != nil && recipeVersion != nil && recipe != nil
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = container.mainContext
    let recipe = Recipe(title: "Apple Pie", ingredients: "6 apples\n1 cup sugar", instructions: "Bake 50 min")
    context.insert(recipe)
    recipe.createFirstVersionIfNeeded(in: context)
    let cook = Cook(
        recipe: recipe,
        recipeVersion: recipe.currentVersion,
        rating: 8,
        adjustments: "Used less sugar and baked two minutes longer."
    )
    context.insert(cook)
    return NewVersionFromCookView(cook: cook)
        .modelContainer(container)
}
