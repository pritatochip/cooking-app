//
//  RecipeTextRecognizer.swift
//  CookingApp
//

import Foundation
import ImageIO
import Vision

/// Reads text from recipe photos and screenshots on the device, using Apple's
/// Vision framework. Images never leave the phone.
nonisolated enum RecipeTextRecognizer {

    /// The combined result for all selected images.
    struct Result: Sendable {
        /// All recognized text in image order, for the parser.
        var text: String
        /// The same text with "Image 1", "Image 2" markers, for the user to look back at.
        var textWithImageMarkers: String
        /// Plain-language problems, e.g. "We couldn't find any text in image 2."
        var warnings: [String]
        /// Whether every image looked like a screenshot (vs. a camera photo).
        var allScreenshots: Bool

        var hasText: Bool {
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Recognizes text in each image, one after another, keeping the given order.
    @concurrent
    static func recognizeText(in images: [Data]) async -> Result {
        var pageTexts: [String] = []
        var markedPages: [String] = []
        var warnings: [String] = []
        var allScreenshots = !images.isEmpty
        let label = images.count == 1 ? { (_: Int) in "the image" } : { "image \($0)" }

        for (index, data) in images.enumerated() {
            if Task.isCancelled { break }
            let number = index + 1
            if !isLikelyScreenshot(data) {
                allScreenshots = false
            }

            do {
                let text = try await recognizeText(in: data)
                if text.isEmpty {
                    warnings.append("We couldn't find any text in \(label(number)).")
                } else {
                    pageTexts.append(text)
                }
                markedPages.append(images.count > 1 ? "— Image \(number) —\n\(text)" : text)
            } catch {
                warnings.append("We couldn't read \(label(number)). Try a clearer, well-lit photo.")
            }
        }

        return Result(
            // Pages are joined with a single line break so a sentence that
            // continues onto the next screenshot can be rejoined by the parser.
            text: pageTexts.joined(separator: "\n"),
            textWithImageMarkers: markedPages.joined(separator: "\n\n"),
            warnings: warnings,
            allScreenshots: allScreenshots
        )
    }

    /// The text in one image, line by line, with blank lines where there are
    /// clear gaps between blocks of text (e.g. between a list and a paragraph).
    static func recognizeText(in data: Data) async throws -> String {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate        // slower, but much better on photos and handwriting
        request.usesLanguageCorrection = true
        request.automaticallyDetectsLanguage = true

        let observations = try await request.perform(on: data, orientation: orientation(of: data))

        // Each observation is roughly one line of text, in reading order.
        let lines: [(text: String, box: CGRect)] = observations.compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string
                .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
            return (text, observation.boundingBox.cgRect)
        }
        guard !lines.isEmpty else { return "" }

        // A vertical gap noticeably bigger than a line's height suggests a new block.
        let heights = lines.map(\.box.height).sorted()
        let typicalHeight = heights[heights.count / 2]

        var output = lines[0].text
        for (previous, current) in zip(lines, lines.dropFirst()) {
            // Vision's coordinates start at the bottom, so the next line is lower (smaller y).
            let gap = previous.box.minY - current.box.maxY
            output += gap > typicalHeight * 0.9 ? "\n\n" : "\n"
            output += current.text
        }
        return output
    }

    // MARK: Image details

    /// The orientation saved in the image, so sideways photos are read correctly.
    private static func orientation(of data: Data) -> CGImagePropertyOrientation? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let raw = properties[kCGImagePropertyOrientation] as? UInt32 else { return nil }
        return CGImagePropertyOrientation(rawValue: raw)
    }

    /// Screenshots are marked "Screenshot" by iOS and have no camera details;
    /// camera photos record the camera's make and model.
    static func isLikelyScreenshot(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return false
        }
        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        if let comment = exif?[kCGImagePropertyExifUserComment] as? String,
           comment.localizedCaseInsensitiveContains("screenshot") {
            return true
        }
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let hasCameraInfo = tiff?[kCGImagePropertyTIFFModel] != nil || exif?[kCGImagePropertyExifLensModel] != nil
        return !hasCameraInfo
    }
}
