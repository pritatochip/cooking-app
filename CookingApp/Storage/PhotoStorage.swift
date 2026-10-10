//
//  PhotoStorage.swift
//  CookingApp
//

import Foundation
import ImageIO
import UIKit

/// Saves and loads cook photos as JPEG files in the app's local storage.
///
/// Photos are kept on disk (not inside the SwiftData database) so the
/// database stays small and fast. A `Cook` only stores the photo's filename.
enum PhotoStorage {
    /// Photos are shrunk so their longest side is at most this many pixels.
    nonisolated static let maxPixelSize = 1600

    /// JPEG quality from 0 (smallest) to 1 (best).
    nonisolated static let jpegQuality = 0.8

    /// The folder where all cook photos live:
    /// `Application Support/CookPhotos`
    nonisolated static var photosDirectory: URL {
        URL.applicationSupportDirectory.appending(path: "CookPhotos", directoryHint: .isDirectory)
    }

    /// Turns raw image data from the photo library (HEIC, PNG, JPEG, ...) into a
    /// resized, compressed JPEG. Returns `nil` if the data isn't a valid image.
    ///
    /// This can be slow for large photos, so call it off the main thread.
    nonisolated static func makeResizedJPEG(from data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }

        // ImageIO can decode and downscale in one efficient step.
        // `CreateThumbnailWithTransform` also applies the photo's rotation.
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        return UIImage(cgImage: cgImage).jpegData(compressionQuality: jpegQuality)
    }

    /// Writes JPEG data to disk and returns the new file's name.
    nonisolated static func save(jpegData: Data) throws -> String {
        try FileManager.default.createDirectory(
            at: photosDirectory,
            withIntermediateDirectories: true
        )
        let filename = "\(UUID().uuidString).jpg"
        try jpegData.write(to: photosDirectory.appending(path: filename), options: .atomic)
        return filename
    }

    /// Reads a saved photo from disk. Returns `nil` if the file is missing.
    nonisolated static func loadImageData(filename: String) -> Data? {
        try? Data(contentsOf: photosDirectory.appending(path: filename))
    }

    /// Removes a saved photo from disk.
    nonisolated static func delete(filename: String) {
        try? FileManager.default.removeItem(at: photosDirectory.appending(path: filename))
    }
}
