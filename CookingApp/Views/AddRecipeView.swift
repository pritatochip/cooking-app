//
//  AddRecipeView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A form for creating a new recipe. Presented as a sheet.
struct AddRecipeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var sourceURL = ""
    @State private var ingredients = ""
    @State private var instructions = ""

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
            .navigationTitle("New Recipe")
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

    /// Creates the recipe, inserts it into SwiftData, and closes the sheet.
    private func save() {
        let trimmedURL = sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let recipe = Recipe(
            title: trimmedTitle,
            sourceURL: trimmedURL.isEmpty ? nil : trimmedURL,
            ingredients: ingredients,
            instructions: instructions
        )
        modelContext.insert(recipe)
        dismiss()
    }
}

#Preview {
    AddRecipeView()
        .modelContainer(for: [Recipe.self, Cook.self], inMemory: true)
}
