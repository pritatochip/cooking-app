//
//  CookingAppTests.swift
//  CookingAppTests
//
//  Tests for importing recipes from web pages (schema.org Recipe JSON-LD).
//  All fixtures are inline HTML; nothing touches the network or app data.
//

import Foundation
import SwiftData
import Testing
@testable import CookingApp

// MARK: - Fixtures

private let pageURL = URL(string: "https://example.com/chewy-cookies")!

/// A page whose JSON-LD blocks are the given JSON strings, in order.
private func page(_ blocks: String..., head: String = "") -> String {
    let scripts = blocks.map { #"<script type="application/ld+json">\#($0)</script>"# }.joined(separator: "\n")
    return "<html><head>\(head)\(scripts)</head><body><p>Serves 99. Bake 500 minutes.</p></body></html>"
}

/// A complete Recipe object; `extra` adds or overrides top-level fields.
private func recipeJSON(name: String = "Chewy Cookies", type: String = #""Recipe""#, extra: String = "") -> String {
    """
    {
      "@context": "https://schema.org",
      "@type": \(type),
      "name": "\(name)",
      "author": {"@type": "Person", "name": "Sally"},
      "recipeIngredient": ["2 cups flour", "1 cup butter, softened", "1 &frac12; cups chocolate chips"],
      "recipeInstructions": [
        {"@type": "HowToStep", "text": "Cream the butter."},
        {"@type": "HowToStep", "text": "Add the flour."}
      ]\(extra.isEmpty ? "" : ",\n" + extra)
    }
    """
}

private func importedDraft(_ html: String) throws -> ImportDraft {
    guard case .recipe(let draft) = RecipeLinkImporter.result(fromHTML: html, enteredURL: pageURL) else {
        Issue.record("Expected a single recipe")
        throw CancellationError()
    }
    return draft
}

// MARK: - Discovery

struct RecipeDiscoveryTests {

    @Test func plainRecipe() throws {
        let draft = try importedDraft(page(recipeJSON()))
        #expect(draft.title == "Chewy Cookies")
        #expect(draft.originalTitle == "Chewy Cookies")
        #expect(draft.ingredients == "2 cups flour\n1 cup butter, softened\n1 ½ cups chocolate chips")
        #expect(draft.instructions == "Cream the butter.\nAdd the flour.")
        #expect(draft.creatorName == "Sally")
        #expect(draft.sourceType == .website)
        #expect(draft.originalURL == pageURL.absoluteString)
        #expect(draft.warnings.isEmpty)
    }

    @Test func recipeInsideGraph() throws {
        let recipe = recipeJSON(extra: ##""@id": "https://example.com/chewy-cookies#recipe", "publisher": {"@id": "#org"}"##)
        let graph = """
        {
          "@context": "https://schema.org",
          "@graph": [
            {"@type": "WebPage", "@id": "https://example.com/chewy-cookies", "mainEntity": {"@id": "https://example.com/chewy-cookies#recipe"}},
            {"@type": "Organization", "@id": "#org", "name": "Sally's Baking"},
            {"@type": "BreadcrumbList", "itemListElement": [{"@type": "ListItem", "name": "Cookies"}]},
            {"@type": "WebSite", "name": "Sally's Baking Site"},
            \(recipe)
          ]
        }
        """
        let draft = try importedDraft(page(graph))
        #expect(draft.title == "Chewy Cookies")
        // The publisher reference is followed to the Organization's name.
        #expect(draft.sourceName == "Sally's Baking")
    }

    @Test func typeAsArray() throws {
        let draft = try importedDraft(page(recipeJSON(type: #"["Recipe", "NewsArticle"]"#)))
        #expect(draft.title == "Chewy Cookies")
    }

    @Test func recipeInsideTopLevelArray() throws {
        let person = #"{"@type": "Person", "name": "Sally"}"#
        let draft = try importedDraft(page("[" + person + ", " + recipeJSON() + "]"))
        #expect(draft.title == "Chewy Cookies")
    }

    @Test func malformedBlockThenValidRecipe() throws {
        let html = page(#"{"@type": "Organization", "name": "Broken" "#, recipeJSON())
        let draft = try importedDraft(html)
        #expect(draft.title == "Chewy Cookies")
    }

    @Test func rawLineBreakInsideStringIsRepaired() throws {
        let broken = recipeJSON(name: "Chewy\nCookies")  // a literal newline: invalid JSON
        let draft = try importedDraft(page(broken))
        #expect(draft.title == "Chewy Cookies")
    }

    @Test func pageWithNoRecipe() {
        let html = page(
            #"{"@type": "WebPage", "name": "About us"}"#,
            head: #"<title>Best Cookies | Example</title><meta property="og:site_name" content="Example Kitchen">"#
        )
        guard case .noRecipe(let draft) = RecipeLinkImporter.result(fromHTML: html, enteredURL: pageURL) else {
            Issue.record("Expected no recipe")
            return
        }
        // Only declared page details — nothing scraped from the body text.
        #expect(draft.title == "Best Cookies | Example")
        #expect(draft.sourceName == "Example Kitchen")
        #expect(draft.originalURL == pageURL.absoluteString)
        #expect(draft.ingredients.isEmpty)
        #expect(draft.instructions.isEmpty)
        #expect(draft.details.yieldPreview == nil)
        #expect(draft.details.cookTimeMinutes == nil)
        #expect(!draft.warnings.isEmpty)
    }

    @Test func pageWithNoJSONLDAtAll() {
        let result = RecipeLinkImporter.result(fromHTML: "<html><body>Hello</body></html>", enteredURL: pageURL)
        guard case .noRecipe = result else {
            Issue.record("Expected no recipe")
            return
        }
    }
}

// MARK: - Choosing between recipes

struct RecipeSelectionTests {

    @Test func relatedRecipeCardIsIgnored() throws {
        let related = recipeJSON(name: "Brownies", extra: #""url": "https://example.com/brownies""#)
        let own = recipeJSON(extra: #""url": "https://example.com/chewy-cookies/""#)
        let draft = try importedDraft(page(related, own))
        #expect(draft.title == "Chewy Cookies")
    }

    @Test func summaryCardsWithoutIngredientsAreIgnored() throws {
        let card = #"{"@type": "Recipe", "name": "Brownies", "image": "https://example.com/b.jpg"}"#
        let draft = try importedDraft(page(card, recipeJSON()))
        #expect(draft.title == "Chewy Cookies")
    }

    @Test func duplicateRecipeIsNotAmbiguous() throws {
        let draft = try importedDraft(page(recipeJSON(), recipeJSON()))
        #expect(draft.title == "Chewy Cookies")
    }

    @Test func differentCompleteRecipesAskTheUser() {
        let html = page(recipeJSON(name: "Vanilla Frosting"), recipeJSON(name: "Chocolate Frosting"))
        guard case .choices(let drafts) = RecipeLinkImporter.result(fromHTML: html, enteredURL: pageURL) else {
            Issue.record("Expected a choice between recipes")
            return
        }
        #expect(drafts.map(\.title) == ["Vanilla Frosting", "Chocolate Frosting"])
    }
}

// MARK: - Yield

struct RecipeYieldImportTests {

    private func details(yield: String) throws -> RecipeDetailsDraft {
        try importedDraft(page(recipeJSON(extra: #""recipeYield": \#(yield)"#))).details
    }

    @Test func servingsText() throws {
        let details = try details(yield: #""4 servings""#)
        #expect(details.yieldKind == .serves)
        #expect(details.yieldAmountText == "4")
        #expect(details.importedYield?.text == "4 servings")
        #expect(details.yieldPreview?.text == "Serves 4")
    }

    @Test func makesCookies() throws {
        let details = try details(yield: #""Makes 12 cookies""#)
        #expect(details.yieldKind == .makes)
        #expect(details.yieldAmountText == "12")
        #expect(details.yieldUnit == "cookies")
        #expect(details.importedYield?.text == "Makes 12 cookies")
    }

    @Test func servesAndLoafAndRange() throws {
        #expect(try details(yield: #""Serves 4""#).yieldPreview?.text == "Serves 4")
        #expect(try details(yield: #""1 loaf""#).yieldPreview?.text == "Makes 1 loaf")
        let range = try details(yield: #""4 to 6 servings""#)
        #expect(range.yieldAmountText == "4–6")
        #expect(range.importedYield?.text == "4 to 6 servings")
    }

    @Test func bareNumberAndListAndQuantitativeValue() throws {
        // Google's recipe guidelines: a bare number is a number of servings.
        let bare = try details(yield: "4")
        #expect(bare.yieldKind == .serves)
        #expect(bare.importedYield?.text == "4")
        // A list that repeats itself keeps the descriptive entry.
        #expect(try details(yield: #"["4", "4 servings"]"#).importedYield?.text == "4 servings")
        let quantity = try details(yield: #"{"@type": "QuantitativeValue", "value": 18, "unitText": "cookies"}"#)
        #expect(quantity.yieldPreview?.text == "Makes 18 cookies")
    }

    @Test func unparseableYieldIsKeptAsWritten() throws {
        let details = try details(yield: #""Makes about 2 dozen""#)
        #expect(details.yieldKind == .other)
        #expect(details.yieldText == "Makes about 2 dozen")
    }

    /// The original wording is saved next to the parsed amount and unit.
    @MainActor
    @Test func importedYieldWordingIsSaved() throws {
        let container = try ModelContainer(for: RecipeVersion.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let version = RecipeVersion(versionNumber: 1, ingredients: "", instructions: "")
        container.mainContext.insert(version)

        version.apply(try details(yield: #""4 to 6 servings""#))
        #expect(version.yieldText == "4 to 6 servings")
        #expect(version.yieldAmount == 4)
        #expect(version.yieldAmountUpper == 6)
        #expect(version.yieldUnit == "servings")
        #expect(version.yieldDisplay?.text == "Serves 4–6")
    }
}

// MARK: - Times

struct RecipeTimeImportTests {

    @Test(arguments: [
        ("PT15M", 15), ("PT1H", 60), ("PT1H30M", 90), ("PT2H5M", 125),
        ("P0DT1H20M", 80), ("PT90S", 2), ("pt45m", 45), ("15 minutes", 15), ("1 hr 30 mins", 90),
    ])
    func durations(text: String, minutes: Int) {
        #expect(RecipeDuration.minutes(from: text) == minutes)
    }

    @Test(arguments: ["", "P", "PT", "P1M", "overnight", "about 1 hour", "PT1H30"])
    func unreadableDurations(text: String) {
        #expect(RecipeDuration.minutes(from: text) == nil)
    }

    @Test func timesAreImportedAndTotalIsNeverCalculated() throws {
        let draft = try importedDraft(page(recipeJSON(extra: #""prepTime": "PT15M", "cookTime": "PT1H30M""#)))
        #expect(draft.details.prepTimeMinutes == 15)
        #expect(draft.details.cookTimeMinutes == 90)
        #expect(draft.details.totalTimeMinutes == nil)
        #expect(draft.details.additionalTimeMinutes == nil)
    }

    @Test func statedTotalIsKept() throws {
        let draft = try importedDraft(page(recipeJSON(extra: #""prepTime": "PT15M", "cookTime": "PT12M", "totalTime": "PT2H""#)))
        #expect(draft.details.totalTimeMinutes == 120)
    }
}

// MARK: - Instructions and ingredients

struct RecipeContentImportTests {

    private func draft(instructions: String) throws -> ImportDraft {
        try importedDraft(page(#"{"@type": "Recipe", "name": "Pie", "recipeIngredient": ["1 crust"], "recipeInstructions": \#(instructions)}"#))
    }

    @Test func howToSteps() throws {
        let draft = try draft(instructions: #"[{"@type": "HowToStep", "name": "Mix", "text": "<p>Mix the dough.</p>"}, {"@type": "HowToStep", "text": "Bake &amp; cool."}]"#)
        #expect(draft.instructions == "Mix the dough.\nBake & cool.")
    }

    @Test func howToSectionsKeepTheirTitles() throws {
        let draft = try draft(instructions: """
        [
          {"@type": "HowToSection", "name": "For the dough", "itemListElement": [
            {"@type": "HowToStep", "text": "Mix flour and butter."},
            {"@type": "HowToStep", "text": "Chill."}
          ]},
          {"@type": "HowToSection", "name": "For the filling", "itemListElement": [
            {"@type": "HowToStep", "text": "Slice the apples."}
          ]}
        ]
        """)
        #expect(draft.instructions == "For the dough:\nMix flour and butter.\nChill.\nFor the filling:\nSlice the apples.")
        // Stored as titled instruction sections when saved.
        let groups = RecipeTextStructurer.groups(from: draft.instructions)
        #expect(groups.map(\.title) == ["For the dough", "For the filling"])
        #expect(groups.map(\.lines.count) == [2, 1])
    }

    @Test func plainStringAndStringArrayInstructions() throws {
        #expect(try draft(instructions: #""Mix.<br>Bake.""#).instructions == "Mix.\nBake.")
        #expect(try draft(instructions: #"["Mix.", "Bake."]"#).instructions == "Mix.\nBake.")
    }

    @Test func listLabelIsNotAStep() throws {
        let draft = try draft(instructions: #"{"@type": "ItemList", "name": "Instructions", "itemListElement": [{"@type": "HowToStep", "text": "Mix."}]}"#)
        #expect(draft.instructions == "Mix.")
    }

    @Test func ingredientShapes() throws {
        let single = try importedDraft(page(#"{"@type": "Recipe", "name": "A", "recipeIngredient": "2 eggs", "recipeInstructions": "Mix."}"#))
        #expect(single.ingredients == "2 eggs")

        let objects = try importedDraft(page(#"{"@type": "Recipe", "name": "B", "recipeInstructions": "Mix.", "recipeIngredient": [{"@type": "PropertyValue", "value": "2", "unitText": "cups", "name": "flour"}, "1 egg"]}"#))
        #expect(objects.ingredients == "2 cups flour\n1 egg")
    }
}
