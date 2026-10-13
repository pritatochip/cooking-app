//
//  CookFormView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Viewing, editing, or deleting an existing cook. Presented as a sheet.
///
/// New cooks are posted with `AddToFeedView`. Here, casual cooks (no recipe) can
/// change their dish name, and recipe cooks offer "Update Recipe".
struct CookFormView: View {
    /// The recipe this cook follows, or `nil` for a casual cook.
    private let recipe: Recipe?
    /// The cook being edited.
    private let cookToEdit: Cook?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var dishName: String
    @State private var date: Date
    /// `nil` means not rated.
    @State private var rating: Double?
    @State private var note: String
    @State private var kind: CookKind?

    // Photo state
    /// A newly picked photo as a resized, compressed JPEG. Written to disk only on Save.
    @State private var newPhotoJPEGData: Data?
    @State private var isLoadingPhoto = false
    /// Whether to keep the cook's existing photo. Set to `false` when the user taps Remove.
    @State private var keepExistingPhoto = true

    @State private var isShowingDeleteConfirmation = false
    @State private var isShowingUpdateRecipe = false

    /// Edit an existing cook.
    init(cook: Cook) {
        recipe = cook.recipe
        cookToEdit = cook
        _dishName = State(initialValue: cook.displayName)
        _date = State(initialValue: cook.date)
        _rating = State(initialValue: cook.rating)
        _note = State(initialValue: cook.note ?? "")
        _kind = State(initialValue: cook.kind)
    }

    /// The note, trimmed, or `nil` if blank.
    private var trimmedNote: String? {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Whether this is a casual cook (not following a saved recipe).
    private var isCasual: Bool {
        recipe == nil
    }

    private var canSave: Bool {
        !isLoadingPhoto && (!isCasual || !Dish.cleanedName(dishName).isEmpty)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("What did you make?") {
                    if let recipe {
                        LabeledContent("Recipe", value: recipe.title)
                        if let version = cookToEdit?.recipeVersion ?? recipe.currentVersion,
                           recipe.versions.count > 1 {
                            LabeledContent("Version", value: "\(version.versionNumber)")
                        }
                    } else {
                        TextField("Dish name", text: $dishName)
                    }
                }

                PhotoPickerSection(
                    existingFilename: cookToEdit?.photoFilename,
                    keepExistingPhoto: $keepExistingPhoto,
                    newPhotoJPEGData: $newPhotoJPEGData,
                    isLoading: $isLoadingPhoto
                )

                Section("Rating") {
                    RatingPicker(rating: $rating)
                        .padding(.vertical, 4)
                }

                Section("Note") {
                    TextField("Note", text: $note, prompt: Text("Optional"), axis: .vertical)
                        .lineLimit(2...8)
                }

                Section("Details") {
                    Picker("Made or ate", selection: $kind) {
                        Text("Not set").tag(CookKind?.none)
                        ForEach(CookKind.allCases, id: \.self) { kind in
                            Text(kind.label).tag(CookKind?.some(kind))
                        }
                    }
                    DatePicker("Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                }

                if let cookToEdit {
                    Section {
                        // A quiet way to fold what you learned back into the recipe.
                        if cookToEdit.canUpdateRecipe {
                            Button("Update Recipe", systemImage: "square.and.pencil") {
                                isShowingUpdateRecipe = true
                            }
                        }
                        Button("Delete Cook", systemImage: "trash", role: .destructive) {
                            isShowingDeleteConfirmation = true
                        }
                    }
                }
            }
            .navigationTitle("Edit Cook")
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
            .confirmationDialog(
                "Delete this cook?",
                isPresented: $isShowingDeleteConfirmation,
                titleVisibility: .visible
            ) {
                Button("Delete Cook", role: .destructive) {
                    deleteCook()
                }
            } message: {
                Text("This will permanently delete this cook and its photo.")
            }
            .sheet(isPresented: $isShowingUpdateRecipe) {
                if let cookToEdit {
                    NewVersionFromCookView(cook: cookToEdit)
                }
            }
        }
    }

    /// Saves the form, then closes the sheet.
    private func save() {
        if let cookToEdit {
            updateExistingCook(cookToEdit)
        }
        dismiss()
    }

    /// Applies the form's values to an existing cook and cleans up any replaced photo.
    private func updateExistingCook(_ cook: Cook) {
        cook.date = date
        cook.rating = rating
        cook.note = trimmedNote
        cook.kind = kind

        // Casual cooks can be renamed. Reuse a matching dish, or create a new one.
        var previousDish: Dish?
        if isCasual, Dish.matchKey(for: dishName) != Dish.matchKey(for: cook.displayName) {
            previousDish = cook.dish
            cook.dish = Dish.findOrCreate(named: dishName, in: modelContext)
        }

        let oldFilename = cook.photoFilename
        var fileToDelete: String?

        if let newPhotoJPEGData {
            // Replacing: write the new file first. Only drop the old one if that worked.
            if let newFilename = try? PhotoStorage.save(jpegData: newPhotoJPEGData) {
                cook.photoFilename = newFilename
                fileToDelete = oldFilename
            }
        } else if !keepExistingPhoto {
            // Removing: clear the reference and delete the old file.
            cook.photoFilename = nil
            fileToDelete = oldFilename
        }

        // Save the database change before deleting the old file from disk.
        try? modelContext.save()
        if let fileToDelete {
            PhotoStorage.delete(filename: fileToDelete)
        }
        modelContext.deleteDishIfUnused(previousDish)
    }

    private func deleteCook() {
        guard let cookToEdit else { return }
        dismiss()
        modelContext.deleteCook(cookToEdit)
    }
}

#Preview("Edit") {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(title: "Spaghetti Carbonara")
    container.mainContext.insert(recipe)
    recipe.createFirstVersionIfNeeded(in: container.mainContext)
    let cook = Cook(recipe: recipe, recipeVersion: recipe.currentVersion, rating: 8, note: "Great!")
    container.mainContext.insert(cook)
    return CookFormView(cook: cook)
        .modelContainer(container)
}
