//
//  ImportFromPhotosView.swift
//  CookingApp
//

import SwiftUI
import PhotosUI
import ImageIO

/// Choose one or more photos/screenshots of a recipe → read the text → Review Recipe.
///
/// Images are read in the order shown, so a recipe that spans several
/// screenshots or cookbook pages comes out in the right order.
struct ImportFromPhotosView: View {
    /// Called with the draft once the text has been read.
    var onImported: (ImportDraft) -> Void

    /// One selected image.
    private struct PickedImage: Identifiable {
        let id = UUID()
        let data: Data
        let thumbnail: UIImage?
    }

    /// Up to this many images per recipe.
    private let maxImages = 10

    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var images: [PickedImage] = []
    @State private var isLoadingImages = false
    @State private var isReading = false
    @State private var errorMessage: String?
    @State private var readTask: Task<Void, Never>?

    var body: some View {
        Form {
            Section {
                PhotosPicker(
                    selection: $pickerItems,
                    maxSelectionCount: max(maxImages - images.count, 1),
                    selectionBehavior: .ordered,
                    matching: .images
                ) {
                    Label(images.isEmpty ? "Choose Photos or Screenshots" : "Add More", systemImage: "photo.on.rectangle.angled")
                }
                .disabled(images.count >= maxImages || isReading)

                if isLoadingImages {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Adding images…")
                            .foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("Choose every page or screenshot of the recipe — for example, a caption that continues across several screenshots. Text is read on your iPhone.")
            }

            if !images.isEmpty {
                Section {
                    ForEach(Array(images.enumerated()), id: \.element.id) { index, image in
                        HStack(spacing: 14) {
                            Group {
                                if let thumbnail = image.thumbnail {
                                    Image(uiImage: thumbnail)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Color.clear.background(.fill.tertiary)
                                }
                            }
                            .frame(width: 56, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .accessibilityHidden(true)

                            Text("Image \(index + 1)")
                        }
                    }
                    .onMove { images.move(fromOffsets: $0, toOffset: $1) }
                    .onDelete { images.remove(atOffsets: $0) }
                } header: {
                    Text("Reading Order")
                } footer: {
                    Text(images.count > 1
                         ? "Images are read from top to bottom. Tap Edit to reorder, or swipe to remove one."
                         : "Swipe to remove an image.")
                }
            }

            if let errorMessage {
                Section {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }

            Section {
                Button(action: readImages) {
                    HStack(spacing: 8) {
                        if isReading {
                            ProgressView()
                        }
                        Text(isReading ? "Reading Text…" : "Import Recipe")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(images.isEmpty || isReading || isLoadingImages)
            }
        }
        .navigationTitle("Import from Photos")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // Edit shows drag handles for reordering; swiping a row removes it.
            if images.count > 1 && !isReading {
                EditButton()
            }
        }
        .onChange(of: pickerItems) {
            addPickedImages()
        }
        .onDisappear {
            readTask?.cancel()
        }
    }

    // MARK: Actions

    /// Loads newly picked items (in the order they were picked) and adds them to the list.
    private func addPickedImages() {
        let items = pickerItems
        guard !items.isEmpty else { return }
        pickerItems = []  // the picker works as "Add More"; the list below is the source of truth
        errorMessage = nil
        isLoadingImages = true

        Task {
            defer { isLoadingImages = false }
            var failed = 0
            for item in items {
                guard images.count < maxImages else { break }
                if let data = try? await item.loadTransferable(type: Data.self) {
                    let thumbnail = await Task.detached { Self.makeThumbnail(from: data) }.value
                    images.append(PickedImage(data: data, thumbnail: thumbnail))
                } else {
                    failed += 1
                }
            }
            if failed > 0 {
                errorMessage = failed == 1
                    ? "One image couldn't be added. Try choosing it again."
                    : "\(failed) images couldn't be added. Try choosing them again."
            }
        }
    }

    /// Reads the text from every image in order, then builds a draft for review.
    private func readImages() {
        let datas = images.map(\.data)
        errorMessage = nil
        isReading = true

        readTask = Task {
            defer { isReading = false }
            let result = await RecipeTextRecognizer.recognizeText(in: datas)
            guard !Task.isCancelled else { return }

            guard result.hasText else {
                errorMessage = "We couldn't find any text in \(datas.count == 1 ? "this image" : "these images"). Try a clearer, well-lit photo, or paste the recipe text instead."
                return
            }

            var draft = ImportDraft.fromText(
                result.text,
                originalText: result.textWithImageMarkers,
                method: result.allScreenshots ? .screenshotOCR : .photoOCR
            )
            if !result.warnings.isEmpty {
                // Problems reading an image are shown first, never silently dropped.
                draft.warnings.insert(contentsOf: result.warnings, at: 0)
                draft.needsReview = true
            }
            onImported(draft)
        }
    }

    /// A small preview image, created without decoding the full-size photo.
    nonisolated private static func makeThumbnail(from data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 200,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

#Preview {
    NavigationStack {
        ImportFromPhotosView { _ in }
    }
}
