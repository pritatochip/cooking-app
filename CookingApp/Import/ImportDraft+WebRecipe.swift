//
//  ImportDraft+WebRecipe.swift
//  CookingApp
//

import Foundation

/// The page a recipe was imported from.
nonisolated struct WebRecipePage: Equatable, Sendable {
    /// The link the user pasted (after adding "https://" if needed).
    var enteredURL: URL
    /// Where that link ended up after redirects.
    var finalURL: URL
    var metadata: HTMLPageMetadata
    /// The site's name from its JSON-LD WebSite object, if declared.
    var websiteName: String?

    /// The page's stable address: its declared canonical URL, else where it redirected to.
    var sourceURL: URL { metadata.canonicalURL ?? finalURL }

    /// Every URL that identifies this page, for matching recipes to it.
    var identifyingURLs: [URL] { [enteredURL, finalURL, metadata.canonicalURL].compactMap { $0 } }
}

extension ImportDraft {
    // Extension members default to the main actor in this target, so these are
    // marked `nonisolated` to run off the main thread with the importer.

    /// A draft from a structured recipe. Only fields the page actually states
    /// are filled; everything else stays blank for the user to add.
    nonisolated static func fromWebRecipe(_ recipe: SchemaRecipe, page: WebRecipePage) -> ImportDraft {
        var draft = ImportDraft()
        draft.importMethod = .link
        applyPageSource(page, to: &draft)

        // Recipe content.
        draft.title = recipe.name ?? ""
        draft.originalTitle = recipe.name
        // Section titles came from the source's own structure, so they're marked
        // as explicit headings and kept on save without the free-text guess.
        let ingredients = text(from: recipe.ingredientGroups)
        let instructions = text(from: recipe.instructionGroups)
        draft.ingredients = ingredients.text
        draft.instructions = instructions.text
        draft.explicitSectionHeadings = ingredients.headings.union(instructions.headings)
        draft.imageURL = recipe.imageURL
        // The page's own description, shown in Review so it can be edited or removed.
        draft.headnote = recipe.description ?? ""

        // Yield and times. Google's recipe guidelines define a bare-number
        // recipeYield as a number of servings, so "4" here means "Serves 4".
        if let yield = recipe.yieldText {
            draft.details.setImportedYield(yield, bareNumberMeansServings: true)
        }
        draft.details.prepTimeMinutes = recipe.prepTimeMinutes
        draft.details.cookTimeMinutes = recipe.cookTimeMinutes
        // Only a stated total is used; it's never calculated from the parts.
        draft.details.totalTimeMinutes = recipe.totalTimeMinutes

        // Provenance stated by the recipe data, then the page's declared site name.
        draft.creatorName = recipe.authorName
        draft.sourceName = recipe.publisherName ?? page.metadata.siteName ?? page.websiteName

        if recipe.name == nil {
            draft.warnings.append("The page didn't include the recipe's name. Add a title below.")
        }
        if recipe.ingredientCount == 0 {
            draft.warnings.append("No ingredients were found on the page.")
        }
        if recipe.stepCount == 0 {
            draft.warnings.append("No instructions were found on the page.")
        }
        return draft
    }

    /// A draft for a page with no recipe data: only the page's declared title,
    /// site name, and link. No ingredients, steps, yield, or times are guessed.
    nonisolated static func fromWebPageWithoutRecipe(_ page: WebRecipePage) -> ImportDraft {
        var draft = ImportDraft()
        draft.importMethod = .link
        applyPageSource(page, to: &draft)
        draft.title = page.metadata.title ?? ""
        draft.sourceName = page.metadata.siteName ?? page.websiteName
        draft.warnings = [
            "We couldn't find recipe details on this page, so the ingredients and steps weren't filled in. Copy them from the website or enter them below — the link is saved as the source.",
        ]
        return draft
    }

    private nonisolated static func applyPageSource(_ page: WebRecipePage, to draft: inout ImportDraft) {
        draft.sourceType = .website
        draft.originalURL = page.sourceURL.absoluteString
        // Keep the pasted link too when it's a different page address (e.g. a short link).
        let enteredKey = RecipeCandidateSelector.pageKey(page.enteredURL)
        if enteredKey != RecipeCandidateSelector.pageKey(page.sourceURL) {
            draft.enteredURL = page.enteredURL.absoluteString
        }
    }

    /// Lines for the ingredient or instruction text field. A group's title is
    /// written as a "Title:" line — the editable form Review Recipe shows — and
    /// returned in `headings`, so it's saved as a section even if it has digits
    /// or is long ("Step 1: The Dough").
    nonisolated static func text(from groups: [RecipeTextStructurer.Group]) -> (text: String, headings: Set<String>) {
        var lines: [String] = []
        var headings: Set<String> = []
        for group in groups {
            if let title = group.title?.trimmingCharacters(in: CharacterSet(charactersIn: ": ").union(.whitespaces)), !title.isEmpty {
                let heading = "\(title):"
                lines.append(heading)
                headings.insert(heading)
            }
            lines.append(contentsOf: group.lines)
        }
        return (lines.joined(separator: "\n"), headings)
    }
}
