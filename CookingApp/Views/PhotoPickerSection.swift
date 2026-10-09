//
//  PhotoPickerSection.swift
//  CookingApp
//

import SwiftUI
import PhotosUI

/// A form section for choosing, previewing, changing, or removing one photo.
///
/// The picked photo is resized and compressed in the background and handed
/// back as JPEG data. Nothing is written to disk here — the parent form does
/// that when the user taps Save.
struct PhotoPickerSection: View {
    /// A photo already saved for this cook (when editing), if any.
    var existingFilename: String? = nil
    /// Whether to keep `existingFilename`. Set to `false` when the user taps Remove.
    @Binding var keepExistingPhoto: Bool
    /// The newly picked photo as a resized JPEG, or `nil` if none was picked.
    @Binding var newPhotoJPEGData: Data?
    /// `true` while a picked photo is being prepared.
    @Binding var isLoading: Bool

    @State private var selectedItem: PhotosPickerItem?
    @State private var newPhotoPreview: UIImage?

    /// The saved photo currently shown, if the user is keeping it.
    private var shownExistingFilename: String? {
        keepExistingPhoto ? existingFilename : nil
    }

    private var hasPhoto: Bool {
        newPhotoPreview != nil || shownExistingFilename != nil
    }

    var body: some View {
        Section("Photo") {
            if isLoading {
                ProgressView()
                    .frame(maxWidth: .infinity)
            } else if let newPhotoPreview {
                CookPhotoImage(image: newPhotoPreview)
                    .listRowInsets(EdgeInsets())
            } else if let shownExistingFilename {
                CookPhotoView(filename: shownExistingFilename)
                    .listRowInsets(EdgeInsets())
            }

            PhotosPicker(selection: $selectedItem, matching: .images) {
                Label(hasPhoto ? "Change Photo" : "Choose Photo", systemImage: "photo.on.rectangle")
            }

            if hasPhoto {
                Button("Remove Photo", systemImage: "trash", role: .destructive) {
                    selectedItem = nil
                    newPhotoJPEGData = nil
                    newPhotoPreview = nil
                    keepExistingPhoto = false
                }
            }
        }
        .task(id: selectedItem) {
            await loadSelectedPhoto()
        }
    }

    /// Loads the picked photo, then resizes and compresses it in the background.
    private func loadSelectedPhoto() async {
        guard let selectedItem else {
            newPhotoJPEGData = nil
            newPhotoPreview = nil
            return
        }

        isLoading = true
        defer { isLoading = false }

        guard let originalData = try? await selectedItem.loadTransferable(type: Data.self) else {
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
}
