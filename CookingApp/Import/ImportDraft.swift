//
//  ImportDraft.swift
//  CookingApp
//

import Foundation
import SwiftData

/// How a recipe got into the app. Saved as `RecipeSource.importMethod`.
/// The raw strings are persisted, so never rename them.
nonisolated enum ImportMethod: String, Hashable, Sendable {
    case manual         // typed in by the user ("Create My Own")
    case link           // imported from a web link
    case photoOCR       // text read from photos (e.g. a cookbook page or handwritten card)
    case screenshotOCR  // text read from screenshots (e.g. an Instagram caption)
    case pastedText     // pasted recipe text
}

/// A recipe *before* the user approves it. Not saved anywhere until the user taps Save.
///
/// Every way of adding a recipe — typing it, a website link, and later photos,
/// screenshots, pasted text, or shared social links — produces an `ImportDraft`.
/// The draft is shown in `ReviewRecipeView`, and `saveAsNewRecipe(in:)` is the one
/// place that turns any draft into a real Recipe.
///
/// Recipe content (title, ingredients, instructions) is kept separate from
/// source details (who/where it came from). Source fields stay `nil` unless
/// they were actually found — nothing is guessed.
nonisolated struct ImportDraft: Hashable, Sendable {
    // MARK: The user's recipe
    var title = ""
    var ingredients = ""
    var instructions = ""
    /// Yield and times. Shown for review and correction before saving.
    var details = RecipeDetailsDraft()
    /// Recipe-level notes (tips, storage, substitutions) — not ingredient notes.
    var notes = ""
    /// A description or headnote, only when a structured source provides one.
    var headnote = ""
    /// Heading lines in `ingredients`/`instructions` that a trusted source marked
    /// as sections (e.g. "Burger Bowls:" from a recipe card). They become sections
    /// on save even if they wouldn't pass the free-text heading guess. If the user
    /// edits or deletes one during review, the edited text is what counts.
    var explicitSectionHeadings: Set<String> = []

    // MARK: Where it came from
    var sourceType: RecipeSourceType = .original
    /// e.g. "Instagram". Only for platforms; websites use `sourceName`.
    var platformName: String?
    /// The person who made the recipe, e.g. "Claire Saffitz" or "@bakername".
    var creatorName: String?
    /// The publication or site, e.g. "NYT Cooking" or "Sally's Baking Addiction".
    var sourceName: String?
    /// The recipe's name as published (kept even if the user renames their copy).
    var originalTitle: String?
    var originalURL: String?
    /// The link the user pasted, when it differs from `originalURL`
    /// (e.g. a short link that redirected to the recipe page).
    var enteredURL: String?
    var importMethod: ImportMethod = .manual

    /// `false` when nobody has said where the recipe came from (e.g. a photo or
    /// pasted text). Then `sourceType` holds a neutral fallback like `.photo`.
    var isSourceSpecified = true

    // MARK: Import extras (not saved)
    /// A picture of the dish found at the source, if any.
    var imageURL: URL?
    /// Friendly notes about anything the import couldn't find.
    var warnings: [String] = []
    /// Whether the import was guessed rather than clearly structured, so the user
    /// should look it over. Shown as a simple message — never as a score.
    var needsReview = false
    /// The full text read from photos or pasted in, shown during review so the
    /// user can copy from it. Saved unchanged as `RecipeSource.originalText`.
    var rawText: String?

    /// A blank draft for "Create My Own".
    static var manual: ImportDraft { ImportDraft() }

    var isImported: Bool {
        importMethod != .manual
    }
}

// MARK: - Source display

extension ImportDraft {
    /// The source type that will be saved.
    var effectiveSourceType: RecipeSourceType {
        sourceType
    }

    /// The answer to "Where is this recipe from?", or `nil` for "Not sure".
    var chosenSourceType: RecipeSourceType? {
        get { isSourceSpecified ? sourceType : nil }
        set {
            if let newValue {
                sourceType = newValue
                isSourceSpecified = true
            } else {
                sourceType = unspecifiedSourceType
                isSourceSpecified = false
            }
        }
    }

    /// What to record when the user doesn't say where a recipe came from:
    /// just how it was captured, which is always true.
    var unspecifiedSourceType: RecipeSourceType {
        switch importMethod {
        case .photoOCR: .photo
        case .screenshotOCR: .screenshot
        case .link: .website
        case .manual, .pastedText: .other
        }
    }

    /// The source's domain, e.g. "sallysbakingaddiction.com".
    var host: String? {
        guard usesLink else { return nil }
        return Self.clean(originalURL).flatMap(RecipeSource.displayHost(for:))
    }

    // Which source details make sense for the chosen kind of source.
    // Details that don't apply (e.g. a link for a family recipe) aren't saved.

    var usesCreator: Bool { chosenSourceType != .original }
    var usesSourceName: Bool {
        switch chosenSourceType {
        case .original, .instagram, .tiktok, .youtube, .friend: false
        default: true
        }
    }
    var usesLink: Bool {
        switch chosenSourceType {
        case .original, .cookbook, .friend: false
        default: true
        }
    }
    var usesOriginalTitle: Bool { chosenSourceType != .original }

    /// Whether any source detail (creator, publication, link) has been filled in.
    private var hasSourceDetails: Bool {
        Self.clean(sourceName) != nil || Self.clean(creatorName) != nil || host != nil
    }

    /// The main source line, e.g. "Sally's Baking Addiction" or "Instagram · @creator".
    var attributionHeadline: String {
        if !isSourceSpecified && !hasSourceDetails {
            return "Source not specified"
        }
        switch effectiveSourceType {
        case .original:
            return "Original recipe"
        case .instagram, .tiktok, .youtube:
            let platform = Self.clean(platformName) ?? effectiveSourceType.displayName
            return [platform, RecipeSource.handle(for: Self.clean(creatorName))]
                .compactMap { $0 }
                .joined(separator: " · ")
        default:
            let name = usesSourceName ? Self.clean(sourceName) : nil
            return name ?? Self.clean(creatorName) ?? host ?? effectiveSourceType.choiceLabel
        }
    }

    /// A secondary source line, e.g. "By Claire Saffitz · cooking.nytimes.com".
    var attributionDetail: String? {
        if !isSourceSpecified && !hasSourceDetails {
            switch importMethod {
            case .photoOCR: return "Read from your photos"
            case .screenshotOCR: return "Read from your screenshots"
            case .pastedText: return "Pasted text"
            case .manual, .link: return nil
            }
        }
        switch effectiveSourceType {
        case .original:
            return "Created by you"
        case .instagram, .tiktok, .youtube:
            return host
        default:
            var parts: [String] = []
            if let creator = Self.clean(creatorName), creator != attributionHeadline {
                parts.append("By \(creator)")
            }
            if let host, host != attributionHeadline {
                parts.append(host)
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    /// Trims text and turns blank text into `nil`.
    nonisolated static func clean(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}

// MARK: - Saving

extension ImportDraft {
    /// Turns this draft into a real recipe. This is the single save path for every
    /// way of adding a recipe. It creates:
    /// - the Recipe,
    /// - Version 1 (from the reviewed ingredients, instructions, yield, times, and notes),
    ///   set as current. Its structured ingredients are parsed from this reviewed text,
    ///   so edits made during review are what gets parsed,
    /// - a RecipeSource recording where it came from,
    /// - a link to a Dish (reusing one with the same name if it exists).
    @MainActor
    @discardableResult
    func saveAsNewRecipe(in context: ModelContext) -> Recipe {
        let title = Self.clean(self.title) ?? "Untitled Recipe"
        let url = usesLink ? Self.clean(originalURL) : nil
        let ingredients = self.ingredients.trimmingCharacters(in: .whitespacesAndNewlines)
        let instructions = self.instructions.trimmingCharacters(in: .whitespacesAndNewlines)

        let recipe = Recipe(
            title: title,
            sourceURL: url,  // legacy field, kept in sync
            ingredients: ingredients,
            instructions: instructions
        )
        context.insert(recipe)

        // Version 1 is exactly the content the user reviewed, and becomes current.
        recipe.createFirstVersionIfNeeded(in: context, explicitHeadings: explicitSectionHeadings)
        recipe.currentVersion?.apply(details)
        recipe.currentVersion?.notes = Self.clean(notes)
        recipe.currentVersion?.headnote = Self.clean(headnote)

        // Provenance is stored field by field, never squashed into one string.
        // Only details that apply to the chosen kind of source are kept
        // ("My own recipe" keeps none).
        let source = RecipeSource(
            sourceType: effectiveSourceType,
            platformName: effectiveSourceType == .original ? nil : Self.clean(platformName),
            creatorName: usesCreator ? Self.clean(creatorName) : nil,
            sourceName: usesSourceName ? Self.clean(sourceName) : nil,
            originalTitle: usesOriginalTitle ? Self.clean(originalTitle) : nil,
            originalURL: url,
            importedAt: .now,
            importMethod: importMethod.rawValue,
            // Kept verbatim (not trimmed) so the source text is never altered.
            originalText: rawText.flatMap { Self.clean($0) == nil ? nil : $0 },
            enteredURL: url == nil ? nil : Self.clean(enteredURL)
        )
        context.insert(source)
        recipe.source = source

        recipe.dish = Dish.findOrCreate(named: title, in: context)

        try? context.save()
        return recipe
    }
}
