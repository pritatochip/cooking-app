//
//  RecipeSource.swift
//  CookingApp
//

import Foundation
import SwiftData

/// Where a recipe came from.
///
/// The raw string values are what get saved, so they must never be renamed.
/// Plain lowercase strings also map easily onto a backend column later.
enum RecipeSourceType: String, CaseIterable, Codable {
    case original       // Created by the user
    case website
    case instagram
    case tiktok
    case youtube
    case cookbook
    case photo
    case screenshot
    case friend         // Another user of the app
    case other

    /// A user-facing name for the source type.
    var displayName: String {
        switch self {
        case .original: "Original recipe"
        case .website: "Website"
        case .instagram: "Instagram"
        case .tiktok: "TikTok"
        case .youtube: "YouTube"
        case .cookbook: "Cookbook"
        case .photo: "Photo"
        case .screenshot: "Screenshot"
        case .friend: "Friend"
        case .other: "Other"
        }
    }
}

/// Provenance details for a recipe: what kind of source it came from and who made it.
@Model
final class RecipeSource {
    var id: UUID

    /// The saved form of `sourceType`. Use `sourceType` in code instead.
    var sourceTypeRaw: String

    /// e.g. "Instagram", "NYT Cooking"
    var platformName: String?
    /// e.g. the chef, blogger, or friend who made the recipe
    var creatorName: String?
    /// e.g. a website's domain or a cookbook's title
    var sourceName: String?
    /// The recipe's title as it appeared at the source
    var originalTitle: String?
    var originalURL: String?

    /// When the recipe was added from this source.
    var importedAt: Date

    /// How the recipe got into the app, e.g. "manual" or "migrated".
    /// Kept as a plain string so new methods can be added without a migration.
    var importMethod: String?

    var notes: String?

    /// The recipe this source describes.
    var recipe: Recipe?

    /// The source type, safely converted from its saved string.
    /// Unknown values (e.g. from a newer app version) are treated as `.other`.
    var sourceType: RecipeSourceType {
        get { RecipeSourceType(rawValue: sourceTypeRaw) ?? .other }
        set { sourceTypeRaw = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        sourceType: RecipeSourceType,
        platformName: String? = nil,
        creatorName: String? = nil,
        sourceName: String? = nil,
        originalTitle: String? = nil,
        originalURL: String? = nil,
        importedAt: Date = .now,
        importMethod: String? = nil,
        notes: String? = nil
    ) {
        self.id = id
        self.sourceTypeRaw = sourceType.rawValue
        self.platformName = platformName
        self.creatorName = creatorName
        self.sourceName = sourceName
        self.originalTitle = originalTitle
        self.originalURL = originalURL
        self.importedAt = importedAt
        self.importMethod = importMethod
        self.notes = notes
    }

    /// A short, friendly line for the UI, e.g. "Original recipe" or "Source: example.com".
    var attributionText: String {
        if sourceType == .original {
            return sourceType.displayName
        }
        let name = sourceName ?? creatorName ?? platformName ?? sourceType.displayName
        return "Source: \(name)"
    }

    /// Points this source at a web URL (or back to "original" if the URL is removed).
    /// Used while the recipe form still has a single "Source URL" field.
    func applyURL(_ url: String?) {
        if let url {
            originalURL = url
            sourceName = Self.displayHost(for: url)
            if sourceType == .original {
                sourceType = .website
            }
        } else {
            originalURL = nil
            if sourceType == .website {
                sourceType = .original
                sourceName = nil
            }
        }
    }

    /// Returns a tidy domain for a URL, e.g. "https://www.example.com/a" → "example.com".
    static func displayHost(for urlString: String) -> String? {
        guard var host = URL(string: urlString)?.host() else { return nil }
        if host.hasPrefix("www.") {
            host.removeFirst(4)
        }
        return host
    }
}
