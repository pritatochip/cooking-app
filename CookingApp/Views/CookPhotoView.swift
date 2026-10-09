//
//  CookPhotoView.swift
//  CookingApp
//

import SwiftUI

/// Displays a photo as a full-width, rounded card image with a fixed 4:3 shape.
struct CookPhotoImage: View {
    let image: UIImage

    var body: some View {
        // A clear 4:3 box sets the size; the photo fills it and is cropped to fit.
        Color.clear
            .aspectRatio(4 / 3, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

/// Loads a saved cook photo from disk (off the main thread) and displays it.
struct CookPhotoView: View {
    let filename: String
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                CookPhotoImage(image: image)
            } else {
                // Reserve the space while the photo loads so the row doesn't jump.
                RoundedRectangle(cornerRadius: 12)
                    .fill(.quaternary)
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .frame(maxWidth: .infinity)
            }
        }
        .task(id: filename) {
            let filename = filename
            let data = await Task.detached {
                PhotoStorage.loadImageData(filename: filename)
            }.value
            image = data.flatMap { UIImage(data: $0) }
        }
    }
}
