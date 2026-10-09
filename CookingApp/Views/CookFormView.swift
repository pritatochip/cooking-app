//
//  CookFormView.swift
//  CookingApp
//

import SwiftUI
import SwiftData
import PhotosUI

/// A form for logging a new cook or editing/deleting an existing one. Presented as a sheet.
///
/// - `CookFormView(recipe: someRecipe)` logs a new cook for that recipe.
/// - `CookFormView(cook: someCook)` edits that cook in place.
struct CookFormView: View {
    /// The recipe a new cook will belong to (only used when adding).
    private let recipe: Recipe?
    /// The cook being edited, or `nil` when adding a new one.
    private let cookToEdit: Cook?

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var date: Date
    @State private var rating: Int
    @State private var notes: String
    @State private var wouldMakeAgain: Bool

    // Photo state
    @State private var selectedPhotoItem: PhotosPickerItem?
    /// A newly picked photo as a resized, compressed JPEG. Written to disk only on Save.
    @State private var newPhotoJPEGData: Data?
    /// A preview image built from `newPhotoJPEGData`.
    @State private var newPhotoPreview: UIImage?
    @State private var isLoadingPhoto = false
    /// Whether to keep the cook's existing photo. Set to `false` when the user taps Remove.
    @State private var keepExistingPhoto = true

    @State private var isShowingDeleteConfirmation = false

    /// Log a new cook for a recipe.
    init(recipe: Recipe) {
        self.recipe = recipe
        cookToEdit = nil
        _date = State(initialValue: .now)
        _rating = State(initialValue: 5)
        _notes = State(initialValue: "")
        _wouldMakeAgain = State(initialValue: true)
    }

    /// Edit an existing cook.
    init(cook: Cook) {
        recipe = cook.recipe
        cookToEdit = cook
        _date = State(initialValue: cook.date)
        _rating = State(initialValue: min(max(Int(cook.rating.rounded()), 1), 10))
        _notes = State(initialValue: cook.notes)
        _wouldMakeAgain = State(initialValue: cook.wouldMakeAgain)
    }

    /// The filename of the saved photo currently shown, if the user is keeping it.
    private var existingPhotoFilename: String? {
        keepExistingPhoto ? cookToEdit?.photoFilename : nil
    }

    /// Whether the form currently shows any photo (new or existing).
    private var hasPhoto: Bool {
        newPhotoPreview != nil || existingPhotoFilename != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                }

                Section("Rating") {
                    Stepper(value: $rating, in: 1...10) {
                        Label("\(rating)/10", systemImage: "star.fill")
                    }
                }

                photoSection

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 120)
                }

                Section {
                    Toggle("Would make again", isOn: $wouldMakeAgain)
                }

                if cookToEdit != nil {
                    Section {
                        Button("Delete Cook", systemImage: "trash", role: .destructive) {
                            isShowingDeleteConfirmation = true
                        }
                    }
                }
            }
            .navigationTitle(cookToEdit == nil ? "Log a Cook" : "Edit Cook")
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
                    .disabled(isLoadingPhoto)
                }
            }
            .task(id: selectedPhotoItem) {
                await loadSelectedPhoto()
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
        }
    }

    private var photoSection: some View {
        Section("Photo") {
            if isLoadingPhoto {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else if let newPhotoPreview {
                CookPhotoImage(image: newPhotoPreview)
                    .listRowInsets(EdgeInsets())
            } else if let existingPhotoFilename {
                CookPhotoView(filename: existingPhotoFilename)
                    .listRowInsets(EdgeInsets())
            }

            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                Label(hasPhoto ? "Change Photo" : "Choose Photo", systemImage: "photo.on.rectangle")
            }

            if hasPhoto {
                Button("Remove Photo", systemImage: "trash", role: .destructive) {
                    selectedPhotoItem = nil
                    newPhotoJPEGData = nil
                    newPhotoPreview = nil
                    keepExistingPhoto = false
                }
            }
        }
    }

    /// Loads the picked photo, then resizes and compresses it in the background.
    private func loadSelectedPhoto() async {
        guard let selectedPhotoItem else {
            newPhotoJPEGData = nil
            newPhotoPreview = nil
            return
        }

        isLoadingPhoto = true
        defer { isLoadingPhoto = false }

        guard let originalData = try? await selectedPhotoItem.loadTransferable(type: Data.self) else {
            return
        }

        // Resizing a full-size photo is slow, so do it off the main thread.
        let jpegData = await Task.detached {
            PhotoStorage.makeResizedJPEG(from: originalData)
        }.value

        // If the user picked a different photo while this one was loading, ignore it.
        guard !Task.isCancelled, let jpegData else { return }

        newPhotoJPEGData = jpegData
        newPhotoPreview = UIImage(data: jpegData)
    }

    /// Saves the form, then closes the sheet.
    private func save() {
        if let cookToEdit {
            updateExistingCook(cookToEdit)
        } else {
            insertNewCook()
        }
        dismiss()
    }

    private func insertNewCook() {
        guard let recipe else { return }

        // If writing the photo fails, the cook is still saved without it.
        var photoFilename: String?
        if let newPhotoJPEGData {
            photoFilename = try? PhotoStorage.save(jpegData: newPhotoJPEGData)
        }

        let cook = Cook(
            recipe: recipe,
            date: date,
            rating: Double(rating),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            wouldMakeAgain: wouldMakeAgain,
            photoFilename: photoFilename
        )
        modelContext.insert(cook)
    }

    /// Applies the form's values to an existing cook and cleans up any replaced photo.
    private func updateExistingCook(_ cook: Cook) {
        cook.date = date
        cook.rating = Double(rating)
        cook.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        cook.wouldMakeAgain = wouldMakeAgain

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
    }

    private func deleteCook() {
        guard let cookToEdit else { return }
        dismiss()
        modelContext.deleteCook(cookToEdit)
    }
}

#Preview("Log") {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(title: "Spaghetti Carbonara")
    container.mainContext.insert(recipe)
    return CookFormView(recipe: recipe)
        .modelContainer(container)
}

#Preview("Edit") {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(title: "Spaghetti Carbonara")
    container.mainContext.insert(recipe)
    let cook = Cook(recipe: recipe, rating: 8, notes: "Great!", wouldMakeAgain: true)
    container.mainContext.insert(cook)
    return CookFormView(cook: cook)
        .modelContainer(container)
}
