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
/// (`nonisolated` so the importer can use it off the main thread.)
nonisolated enum RecipeSourceType: String, CaseIterable, Codable, Hashable, Sendable {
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

    /// The choices offered for "Where is this recipe from?", in display order.
    /// (Photo and screenshot describe how a recipe was captured, not where it's
    /// from, so they're recorded automatically rather than offered here.)
    static let userChoices: [RecipeSourceType] = [
        .original, .website, .instagram, .tiktok, .youtube, .cookbook, .friend, .other,
    ]

    /// The label for this choice in "Where is this recipe from?".
    var choiceLabel: String {
        switch self {
        case .original: "My own recipe"
        case .friend: "Family / Friend"
        default: displayName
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

    /// The full text the recipe was imported from (read from photos or
    /// screenshots, or pasted), exactly as captured, before any parsing or
    /// editing. `nil` for recipes typed in by hand or saved before this existed.
    var originalText: String?

    /// The link the user pasted when importing, if it differs from
    /// `originalURL` (e.g. a short link that redirected to the recipe page).
    var enteredURL: String?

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
        notes: String? = nil,
        originalText: String? = nil,
        enteredURL: String? = nil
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
        self.originalText = originalText
        self.enteredURL = enteredURL
    }

    /// A short, quiet line for the UI, such as:
    /// "Original recipe", "Adapted from sallysbakingaddiction.com",
    /// "Imported from Instagram · @creator", or "From Grandma".
    /// (Computed only — nothing extra is stored.)
    var attributionText: String {
        switch sourceType {
        case .original:
            return "Original recipe"
        case .website:
            // e.g. "Adapted from Claire Saffitz · NYT Cooking", or just the site's domain
            // when that's all we know. Only names that were actually recorded are shown.
            let site = sourceName ?? platformName ?? originalURL.flatMap(Self.displayHost(for:))
            let names = [creatorName, site].compactMap { $0 }
            return names.isEmpty ? "Adapted from the web" : "Adapted from \(names.joined(separator: " · "))"
        case .instagram, .tiktok, .youtube:
            let platform = platformName ?? sourceType.displayName
            if let handle = Self.handle(for: creatorName) {
                return "Imported from \(platform) · \(handle)"
            }
            return "Imported from \(platform)"
        case .cookbook:
            // e.g. "From Dessert Person · Claire Saffitz"
            let names = [sourceName, creatorName].compactMap { $0 }
            return names.isEmpty ? "From a cookbook" : "From \(names.joined(separator: " · "))"
        case .friend:
            return "From \(creatorName ?? sourceName ?? "family or a friend")"
        case .photo, .screenshot:
            // The source wasn't specified; show any details the user added,
            // otherwise just how the recipe was captured.
            if let name = sourceName ?? creatorName {
                return "From \(name)"
            }
            return sourceType == .photo ? "Saved from a photo" : "Saved from a screenshot"
        case .other:
            return sourceName ?? creatorName ?? platformName ?? "Saved recipe"
        }
    }

    /// Formats a creator name as a social handle: "sallyb" → "@sallyb".
    /// Names with spaces ("Sally Baker") are shown as-is.
    nonisolated static func handle(for creator: String?) -> String? {
        guard let creator = creator?.trimmingCharacters(in: .whitespaces), !creator.isEmpty else {
            return nil
        }
        if creator.hasPrefix("@") || creator.contains(" ") {
            return creator
        }
        return "@\(creator)"
    }

    /// Points this source at a different web URL (or back to "original" if the URL is removed).
    /// Used by Edit Recipe's single "Source URL" field. Call it only when the URL actually
    /// changed, so recorded provenance (creator, publication) is never overwritten needlessly.
    func applyURL(_ url: String?) {
        if let url {
            // A publication name from a different website no longer applies.
            if let old = originalURL, Self.displayHost(for: old) != Self.displayHost(for: url) {
                sourceName = nil
            }
            originalURL = url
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
    nonisolated static func displayHost(for urlString: String) -> String? {
        guard var host = URL(string: urlString)?.host() else { return nil }
        if host.hasPrefix("www.") {
            host.removeFirst(4)
        }
        return host
    }
}
