//
//  QuickLogView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A fast way to log something you made. Only the dish name is required.
///
/// Optionally, the user can pick a saved recipe, which links the cook to that
/// recipe, its current version, and its dish.
struct QuickLogView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var dishName = ""
    @State private var selectedRecipe: Recipe?
    @State private var date = Date.now
    @State private var note = ""
    @State private var isRated = false
    @State private var rating = 7

    // Photo state
    @State private var newPhotoJPEGData: Data?
    @State private var isLoadingPhoto = false
    @State private var keepExistingPhoto = true

    @FocusState private var isDishNameFocused: Bool

    private var canSave: Bool {
        !isLoadingPhoto && (selectedRecipe != nil || !Dish.cleanedName(dishName).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("What did you make?") {
                    if let selectedRecipe {
                        // With a recipe, the dish comes from the recipe.
                        LabeledContent("Recipe", value: selectedRecipe.title)
                        Button("Don't Use a Recipe", role: .destructive) {
                            dishName = ""
                            self.selectedRecipe = nil
                        }
                    } else {
                        TextField("Dish name", text: $dishName, prompt: Text("e.g. Ground Beef & Rice"))
                            .focused($isDishNameFocused)
                            .submitLabel(.done)

                        NavigationLink {
                            RecipePickerView(selection: $selectedRecipe)
                        } label: {
                            Label("Use a saved recipe", systemImage: "book")
                        }
                    }
                }

                PhotoPickerSection(
                    keepExistingPhoto: $keepExistingPhoto,
                    newPhotoJPEGData: $newPhotoJPEGData,
                    isLoading: $isLoadingPhoto
                )

                Section {
                    Toggle("Add a rating", isOn: $isRated.animation())
                    if isRated {
                        Stepper(value: $rating, in: 1...10) {
                            Label("\(rating)/10", systemImage: "star.fill")
                        }
                    }
                }

                Section("Note") {
                    TextField("Note", text: $note, prompt: Text("e.g. Made this after work."), axis: .vertical)
                        .lineLimit(1...6)
                }

                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                }
            }
            .navigationTitle("Log Food")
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
                    .disabled(!canSave)
                }
            }
            .onAppear {
                isDishNameFocused = true
            }
        }
    }

    private func save() {
        // Work out the dish: the recipe's dish, or a matching/new dish from the typed name.
        let dish: Dish?
        if let selectedRecipe {
            selectedRecipe.createDishIfNeeded(in: modelContext)
            dish = selectedRecipe.dish
        } else {
            dish = Dish.findOrCreate(named: dishName, in: modelContext)
        }

        // If writing the photo fails, the cook is still saved without it.
        var photoFilename: String?
        if let newPhotoJPEGData {
            photoFilename = try? PhotoStorage.save(jpegData: newPhotoJPEGData)
        }

        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let cook = Cook(
            recipe: selectedRecipe,
            recipeVersion: selectedRecipe?.currentVersion,
            date: date,
            rating: isRated ? Double(rating) : nil,
            note: trimmedNote.isEmpty ? nil : trimmedNote,
            photoFilename: photoFilename
        )
        modelContext.insert(cook)
        cook.dish = dish

        do {
            try modelContext.save()
        } catch {
            print("QuickLogView: could not save cook: \(error)")
        }
        dismiss()
    }
}

/// A simple list for choosing one of the user's saved recipes.
private struct RecipePickerView: View {
    @Binding var selection: Recipe?

    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if recipes.isEmpty {
                ContentUnavailableView(
                    "No recipes yet",
                    systemImage: "book.closed",
                    description: Text("Save recipes in the Recipes tab to use them here.")
                )
            } else {
                List(recipes) { recipe in
                    Button {
                        selection = recipe
                        dismiss()
                    } label: {
                        Text(recipe.title)
                            .foregroundStyle(.primary)
                    }
                }
            }
        }
        .navigationTitle("Choose a Recipe")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    QuickLogView()
        .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}
