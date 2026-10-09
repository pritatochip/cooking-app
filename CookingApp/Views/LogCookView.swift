//
//  LogCookView.swift
//  CookingApp
//

import SwiftUI
import SwiftData
import PhotosUI

/// A form for logging one time the user cooked a recipe. Presented as a sheet.
struct LogCookView: View {
    let recipe: Recipe

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date.now
    @State private var rating = 5
    @State private var notes = ""
    @State private var wouldMakeAgain = true

    // Photo state
    @State private var selectedPhotoItem: PhotosPickerItem?
    /// The resized, compressed JPEG that will be written to disk on Save.
    @State private var photoJPEGData: Data?
    /// A preview image built from `photoJPEGData`.
    @State private var photoPreview: UIImage?
    @State private var isLoadingPhoto = false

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

                Section("Photo") {
                    if isLoadingPhoto {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if let photoPreview {
                        CookPhotoImage(image: photoPreview)
                            .listRowInsets(EdgeInsets())
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label(
                            photoPreview == nil ? "Choose Photo" : "Change Photo",
                            systemImage: "photo.on.rectangle"
                        )
                    }

                    if photoPreview != nil {
                        Button("Remove Photo", systemImage: "trash", role: .destructive) {
                            selectedPhotoItem = nil
                        }
                    }
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 120)
                }

                Section {
                    Toggle("Would make again", isOn: $wouldMakeAgain)
                }
            }
            .navigationTitle("Log a Cook")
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
        }
    }

    /// Loads the picked photo, then resizes and compresses it in the background.
    private func loadSelectedPhoto() async {
        guard let selectedPhotoItem else {
            photoJPEGData = nil
            photoPreview = nil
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

        photoJPEGData = jpegData
        photoPreview = UIImage(data: jpegData)
    }

    /// Creates a Cook linked to this recipe, saves it, and closes the sheet.
    private func save() {
        // Write the photo to disk first. If that fails, the cook is still saved without it.
        var photoFilename: String?
        if let photoJPEGData {
            photoFilename = try? PhotoStorage.save(jpegData: photoJPEGData)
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
        dismiss()
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(title: "Spaghetti Carbonara")
    container.mainContext.insert(recipe)
    return LogCookView(recipe: recipe)
        .modelContainer(container)
}
