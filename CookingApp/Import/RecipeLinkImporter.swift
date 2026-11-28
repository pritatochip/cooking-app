//
//  RecipeLinkImporter.swift
//  CookingApp
//

import Foundation

/// Problems importing from a link, described in plain language.
nonisolated enum RecipeImportError: LocalizedError, Equatable {
    case invalidLink
    case unsupportedLink
    case unreachable
    case timedOut
    case pageUnavailable(statusCode: Int)
    case notAWebPage

    var errorDescription: String? {
        switch self {
        case .invalidLink: "That doesn't look like a web link"
        case .unsupportedLink: "Only web links can be imported"
        case .unreachable: "Couldn't reach that page"
        case .timedOut: "That page took too long to load"
        case .pageUnavailable: "That page couldn't be opened"
        case .notAWebPage: "That link isn't a web page"
        }
    }

    var recoverySuggestion: String? {
        switch self {
        case .invalidLink:
            "Check the link and try again. It should look like www.example.com/recipe."
        case .unsupportedLink:
            "Use a link that starts with http:// or https://."
        case .unreachable:
            "Check your internet connection and try again."
        case .timedOut:
            "The website may be slow right now. Try again in a moment."
        case .pageUnavailable(let code):
            "The website responded with an error (\(code)). It may be private, moved, or temporarily down."
        case .notAWebPage:
            "Try a link to the recipe's web page instead."
        }
    }
}

/// What importing a link produced.
nonisolated enum RecipeLinkImport: Equatable, Sendable {
    /// The page's recipe, ready for review.
    case recipe(ImportDraft)
    /// The page has several different recipes; the user picks one (best first).
    case choices([ImportDraft])
    /// No recipe data on the page. The draft holds only the page's title,
    /// site name, and link, so the user can enter the recipe themselves.
    case noRecipe(ImportDraft)
}

/// Imports a recipe from a website link.
///
/// Most recipe sites embed a machine-readable copy of each recipe (schema.org
/// "Recipe" JSON-LD). The work is split into small steps, each in its own type:
///
/// 1. `WebPageFetcher` downloads the page (redirects followed).
/// 2. `JSONLDGraph` finds every structured-data object on the page.
/// 3. `SchemaRecipeDecoder` decodes each Recipe object.
/// 4. `RecipeCandidateSelector` picks the page's own recipe.
/// 5. `RecipeCardHTML` recovers ingredient group headings and notes that the
///    JSON-LD leaves out, when the rendered recipe card shows them.
/// 6. `ImportDraft.fromWebRecipe` maps it for Review Recipe.
///
/// Nothing is scraped from the page's visible text: without recipe data,
/// only the page's declared title, site name, and link are used.
nonisolated enum RecipeLinkImporter {

    /// Fetches the page and builds the result. Runs off the main thread.
    @concurrent
    static func importRecipe(from linkText: String) async throws -> RecipeLinkImport {
        let url = try validatedURL(from: linkText)
        let page = try await WebPageFetcher.fetch(url)
        return result(fromHTML: page.html, enteredURL: url, finalURL: page.finalURL)
    }

    /// Builds the import result from a page's HTML. No network access.
    static func result(fromHTML html: String, enteredURL: URL, finalURL: URL? = nil) -> RecipeLinkImport {
        let graph = JSONLDGraph(html: html)
        let page = WebRecipePage(
            enteredURL: enteredURL,
            finalURL: finalURL ?? enteredURL,
            metadata: HTMLPageMetadata(html: html),
            websiteName: graph.nodes(ofType: "WebSite").lazy.compactMap { SchemaRecipeDecoder.text($0["name"]) }.first
        )

        let recipes = graph.nodes(ofType: "Recipe").map { SchemaRecipeDecoder.decode($0, in: graph) }
        let selection = RecipeCandidateSelector.select(
            recipes,
            pageURLs: page.identifyingURLs,
            mainEntityIDs: mainEntityIDs(in: graph)
        )

        switch selection {
        case .single(var recipe):
            // JSON-LD lists ingredients flat on many sites, while the recipe card
            // shows them in groups. Recover those group boundaries when they match.
            if recipe.ingredientGroups.count == 1, recipe.ingredientGroups[0].title == nil,
               let groups = RecipeCardHTML.ingredientGroups(in: html, matching: recipe.ingredientGroups[0].lines) {
                recipe.ingredientGroups = groups
            }
            var draft = ImportDraft.fromWebRecipe(recipe, page: page)
            // Schema.org has no notes field; the recipe card's notes block does.
            if draft.notes.isEmpty, let notes = RecipeCardHTML.notes(in: html) {
                draft.notes = notes
            }
            return .recipe(draft)
        case .ambiguous(let recipes):
            return .choices(recipes.map { .fromWebRecipe($0, page: page) })
        case .none:
            return .noRecipe(.fromWebPageWithoutRecipe(page))
        }
    }

    /// The `@id`s that the page's WebPage/Article objects name as their main entity.
    static func mainEntityIDs(in graph: JSONLDGraph) -> Set<String> {
        let pageTypes = ["WebPage", "ItemPage", "Article", "BlogPosting", "NewsArticle"]
        var ids: Set<String> = []
        for node in graph.nodes where pageTypes.contains(where: { JSONLDGraph.isType(node, $0) }) {
            for value in [node["mainEntity"], node["about"]].compactMap({ $0 }) {
                let references = (value as? [Any]) ?? [value]
                for reference in references {
                    if let id = (reference as? [String: Any])?["@id"] as? String ?? reference as? String {
                        ids.insert(id)
                    }
                }
            }
        }
        return ids
    }

    // MARK: Links

    /// Turns typed text into a web URL, adding "https://" if it was left off.
    static func validatedURL(from text: String) throws -> URL {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // "ftp://…", "file://…": a link, but not a web page.
        if let scheme = trimmed.firstMatch(of: #/^([a-zA-Z][a-zA-Z0-9+.\-]*):\/\//#)?.output.1,
           !["http", "https"].contains(scheme.lowercased()) {
            throw RecipeImportError.unsupportedLink
        }
        guard let url = normalizedURL(from: trimmed) else {
            throw RecipeImportError.invalidLink
        }
        return url
    }

    /// Turns typed text into a web URL, adding "https://" if it was left off.
    /// Returns `nil` for anything that isn't a plausible http(s) link.
    static func normalizedURL(from text: String) -> URL? {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(where: \.isWhitespace) else { return nil }
        let lowercased = text.lowercased()
        if !lowercased.hasPrefix("http://") && !lowercased.hasPrefix("https://") {
            text = "https://" + text
        }
        guard let url = URL(string: text),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = url.host(), host.contains(".") else {
            return nil
        }
        return url
    }
}

/// Downloads a web page's HTML.
nonisolated enum WebPageFetcher {
    struct Page: Sendable {
        var html: String
        /// Where the link ended up after any redirects.
        var finalURL: URL
    }

    static func fetch(_ url: URL) async throws -> Page {
        var request = URLRequest(url: url, timeoutInterval: 20)
        // Some sites only serve full pages to regular browsers.
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            // Redirects are followed automatically; `response.url` is the final page.
            (data, response) = try await URLSession.shared.data(for: request)
        } catch let error as URLError {
            switch error.code {
            case .cancelled: throw CancellationError()
            case .timedOut: throw RecipeImportError.timedOut
            case .unsupportedURL: throw RecipeImportError.unsupportedLink
            default: throw RecipeImportError.unreachable
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw RecipeImportError.unreachable
        }

        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw RecipeImportError.pageUnavailable(statusCode: http.statusCode)
        }
        if let mimeType = response.mimeType, !mimeType.contains("html") {
            throw RecipeImportError.notAWebPage
        }
        return Page(html: decode(data, encodingName: response.textEncodingName), finalURL: response.url ?? url)
    }

    /// The page's text in its declared character set, falling back to UTF-8.
    static func decode(_ data: Data, encodingName: String?) -> String {
        if let encodingName {
            let cfEncoding = CFStringConvertIANACharSetNameToEncoding(encodingName as CFString)
            if cfEncoding != kCFStringEncodingInvalidId {
                let encoding = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cfEncoding))
                if let text = String(data: data, encoding: encoding) {
                    return text
                }
            }
        }
        return String(decoding: data, as: UTF8.self)
    }
}
