//
//  NewVersionFromCookView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Lets the user update their recipe based on a cook.
///
/// The editor starts from the exact version that was cooked (not necessarily the
/// current one) and shows the cook's note as a reference. The user edits the
/// recipe text by hand — the note never changes the recipe automatically.
struct NewVersionFromCookView: View {
    let cook: Cook

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var ingredients: String
    @State private var instructions: String
    @State private var isShowingNoChangesAlert = false

    init(cook: Cook) {
        self.cook = cook
        // Start from the version that was actually used for this cook.
        _ingredients = State(initialValue: cook.recipeVersion?.ingredients ?? "")
        _instructions = State(initialValue: cook.recipeVersion?.instructions ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                if let note = cook.note, !note.isEmpty {
                    Section("Note from this cook") {
                        Text(note)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Ingredients") {
                    TextEditor(text: $ingredients)
                        .frame(minHeight: 120)
                }

                Section {
                    TextEditor(text: $instructions)
                        .frame(minHeight: 160)
                } header: {
                    Text("Instructions")
                } footer: {
                    if let based = cook.recipeVersion {
                        Text("Based on Version \(based.versionNumber), the one you cooked. Your earlier versions and cooking history will stay as they are.")
                    }
                }
            }
            .navigationTitle("Update Recipe")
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
                Text("The ingredients and instructions are the same as the version you cooked.")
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

        recipe.createNewVersion(
            basedOn: parent,
            ingredients: ingredients,
            instructions: instructions,
            changeSummary: nil,
            in: modelContext
        )
        dismiss()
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
        note: "Less sugar and baked two minutes shorter. Best batch yet."
    )
    context.insert(cook)
    return NewVersionFromCookView(cook: cook)
        .modelContainer(container)
}
