//
//  CookPhotoView.swift
//  CookingApp
//

import SwiftUI

/// Displays a photo filling a rounded box of a fixed shape (4:3 by default),
/// cropping any overflow so every photo lines up neatly.
struct CookPhotoImage: View {
    let image: UIImage
    var aspectRatio: CGFloat = 4 / 3
    var cornerRadius: CGFloat = 12

    var body: some View {
        // A clear box sets the size; the photo fills it and is cropped to fit.
        Color.clear
            .aspectRatio(aspectRatio, contentMode: .fit)
            .frame(maxWidth: .infinity)
            .overlay {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .accessibilityHidden(true)
    }
}

/// Loads a saved cook photo from disk (off the main thread) and displays it.
struct CookPhotoView: View {
    let filename: String
    var aspectRatio: CGFloat = 4 / 3
    var cornerRadius: CGFloat = 12

    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                CookPhotoImage(image: image, aspectRatio: aspectRatio, cornerRadius: cornerRadius)
            } else {
                // Reserve the space while the photo loads so the layout doesn't jump.
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(.fill.tertiary)
                    .aspectRatio(aspectRatio, contentMode: .fit)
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
