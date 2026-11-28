//
//  RecipeCandidateSelector.swift
//  CookingApp
//

import Foundation
import os

/// Chooses which Recipe on a page is *the* recipe the user meant.
///
/// Pages can include more than one Recipe object: related-recipe cards,
/// carousels, round-ups, or the same recipe declared twice. Candidates are
/// scored on completeness and on whether they belong to this page. Only a
/// clear winner is picked automatically; complete, genuinely different
/// recipes that score about the same are returned for the user to choose.
nonisolated enum RecipeCandidateSelector {

    enum Selection: Equatable, Sendable {
        /// No usable recipe (none has ingredients or steps).
        case none
        case single(SchemaRecipe)
        /// Several complete, different recipes, best first.
        case ambiguous([SchemaRecipe])
    }

    struct ScoredCandidate {
        var recipe: SchemaRecipe
        var score: Int
        var reasons: [String]
        /// Document order, for stable tie-breaking.
        var index: Int

        /// Has both ingredients and steps.
        var isComplete: Bool { recipe.ingredientCount > 0 && recipe.stepCount > 0 }
    }

    /// Candidates closer than this are treated as a tie.
    static let ambiguityMargin = 3

    private static let logger = Logger(subsystem: "CookingApp", category: "RecipeImport")

    /// - Parameters:
    ///   - recipes: Every Recipe found on the page, in document order.
    ///   - pageURLs: URLs that identify this page (entered, final, canonical).
    ///   - mainEntityIDs: `@id`s that the page's WebPage/Article declares as its main entity.
    static func select(_ recipes: [SchemaRecipe], pageURLs: [URL], mainEntityIDs: Set<String>) -> Selection {
        let pageKeys = Set(pageURLs.compactMap(pageKey))

        var scored = deduplicated(recipes).enumerated().map { index, recipe in
            score(recipe, index: index, pageKeys: pageKeys, mainEntityIDs: mainEntityIDs)
        }
        // A recipe card without ingredients or steps can't be imported.
        scored.removeAll { $0.recipe.ingredientCount == 0 && $0.recipe.stepCount == 0 }
        scored.sort { ($0.score, -$0.index) > ($1.score, -$1.index) }

        guard let best = scored.first else {
            logger.debug("No usable Recipe among \(recipes.count) candidate(s).")
            return .none
        }

        // Complete recipes that score about as well as the best, and differ from it.
        let rivals = scored.dropFirst().filter { candidate in
            best.isComplete && candidate.isComplete
                && best.score - candidate.score < ambiguityMargin
                && isMateriallyDifferent(candidate.recipe, best.recipe)
        }

        for candidate in scored {
            logger.debug("Recipe candidate \"\(candidate.recipe.name ?? "untitled", privacy: .public)\" scored \(candidate.score): \(candidate.reasons.joined(separator: ", "), privacy: .public)")
        }

        if rivals.isEmpty {
            logger.debug("Selected \"\(best.recipe.name ?? "untitled", privacy: .public)\".")
            return .single(best.recipe)
        }
        logger.debug("Ambiguous: \(rivals.count + 1) similar recipes; asking the user.")
        return .ambiguous([best.recipe] + rivals.map(\.recipe))
    }

    // MARK: Scoring

    static func score(_ recipe: SchemaRecipe, index: Int, pageKeys: Set<String>, mainEntityIDs: Set<String>) -> ScoredCandidate {
        var score = 0
        var reasons: [String] = []
        func add(_ points: Int, _ reason: String) {
            score += points
            reasons.append("\(reason) (\(points > 0 ? "+" : "")\(points))")
        }

        if recipe.name != nil { add(1, "name") }
        if recipe.ingredientCount > 0 { add(3, "ingredients") }
        if recipe.stepCount > 0 { add(3, "instructions") }
        if recipe.yieldText != nil { add(1, "yield") }
        if recipe.hasAnyTime { add(1, "times") }

        if let id = recipe.id, mainEntityIDs.contains(id) {
            add(6, "page's main entity")
        }

        // Belongs to this page: its url, mainEntityOfPage, or @id points here.
        let ownKeys = [recipe.url, recipe.mainEntityOfPage, recipe.id.flatMap(URL.init(string:))]
            .compactMap { $0.flatMap(pageKey) }
        if ownKeys.contains(where: pageKeys.contains) {
            add(6, "matches page URL")
        } else if let url = recipe.url, let key = pageKey(url), !pageKeys.contains(key) {
            // A recipe that links to a different page is a related-recipe card.
            add(-8, "links to another page")
        }

        return ScoredCandidate(recipe: recipe, score: score, reasons: reasons, index: index)
    }

    // MARK: Comparing

    /// Removes repeats of the same recipe (some pages declare it twice),
    /// keeping the fuller copy in its first position.
    static func deduplicated(_ recipes: [SchemaRecipe]) -> [SchemaRecipe] {
        var result: [SchemaRecipe] = []
        for recipe in recipes {
            if let existing = result.firstIndex(where: { !isMateriallyDifferent($0, recipe) }) {
                if fullness(recipe) > fullness(result[existing]) {
                    result[existing] = recipe
                }
            } else {
                result.append(recipe)
            }
        }
        return result
    }

    /// Different names, or different ingredients when both have them.
    static func isMateriallyDifferent(_ a: SchemaRecipe, _ b: SchemaRecipe) -> Bool {
        func normalized(_ text: String?) -> String {
            (text ?? "").lowercased().filter { $0.isLetter || $0.isNumber }
        }
        if normalized(a.name) != normalized(b.name) { return true }
        let aLines = a.ingredientGroups.flatMap(\.lines).map(normalized)
        let bLines = b.ingredientGroups.flatMap(\.lines).map(normalized)
        return !aLines.isEmpty && !bLines.isEmpty && aLines != bLines
    }

    private static func fullness(_ recipe: SchemaRecipe) -> Int {
        recipe.ingredientCount + recipe.stepCount
            + (recipe.yieldText == nil ? 0 : 1) + (recipe.hasAnyTime ? 1 : 0)
    }

    /// A comparable form of a page URL: host without "www.", path without a
    /// trailing slash; scheme, query, and fragment ignored.
    static func pageKey(_ url: URL) -> String? {
        guard var host = url.host()?.lowercased() else { return nil }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        var path = url.path()
        while path.hasSuffix("/") { path.removeLast() }
        return host + path.lowercased()
    }
}
