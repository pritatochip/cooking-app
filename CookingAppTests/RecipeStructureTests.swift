//
//  RecipeStructureTests.swift
//  CookingAppTests
//
//  Recipe components and sub-sections: ingredient groups recovered from a
//  recipe card, instruction phases, and explicit vs. guessed headings.
//
//  The main fixture is modeled on the page returned by
//  https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries
//  (Tasty Recipes card): its JSON-LD lists ingredients flat and names each
//  step separately, while the rendered card groups the ingredients under
//  "<p><strong>Burger Bowls:</strong></p>"-style labels. Instruction text is
//  shortened; the markup shape is the page's own.
//

import Foundation
import SwiftData
import Testing
@testable import CookingApp

private let burgerBowlsURL = URL(string: "https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries")!

/// One card ingredient, as the page renders it: a checkbox, then the text split into spans.
private func cardItem(_ html: String, label: String) -> String {
    #"<li data-tr-ingredient-checkbox=""><span class="tr-ingredient-checkbox-container"><input type="checkbox" name="ingredient_checkbox_1" aria-label="\#(label)"><label for="ingredient_checkbox_1"></label></span>\#(html)</li>"#
}

private let burgerBowlsJSONLD = #"""
{"@context":"https://schema.org","@graph":[
 {"@type":"WebPage","@id":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries","name":"Burger Bowls with House Sauce and Ranch Fries - Pinch of Yum"},
 {"@type":"Organization","@id":"https://pinchofyum.com/#organization","name":"Pinch of Yum"},
 {"@type":"BreadcrumbList","itemListElement":[{"@type":"ListItem","position":1,"name":"Recipes"},{"@type":"ListItem","position":2,"name":"Burger Bowls"}]},
 {"@context":"https://schema.org/","@type":"Recipe","name":"Burger Bowls with House Sauce and Ranch Fries",
  "description":"Juicy burger crumbles with ranch fries and house sauce.",
  "author":{"@type":"Person","name":"Lindsay"},
  "url":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries",
  "@id":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries#recipe",
  "recipeIngredient":["1 lb. ground beef (85/15 for the juiciest)","2 teaspoons burger seasoning (one teaspoon per side)","Shredded lettuce","Diced tomatoes","Diced burger pickles","1 22-ounce bag frozen waffle fries","3 tablespoons butter","1 1-ounce packet ranch seasoning mix (or 3 tablespoons)","1/2 cup mayo","2 tablespoons ketchup","1 teaspoon horseradish","1 teaspoon Worcestershire","1/2 teaspoon paprika","1 clove grated garlic"],
  "recipeInstructions":[
   {"@type":"HowToStep","text":"Bake the fries according to package directions. Toss with butter and ranch seasoning.","name":"For the ranch fries","url":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries#instruction-step-1"},
   {"@type":"HowToStep","text":"Whisk your sauce. Taste and season with salt. Or, use a store-bought burger sauce!","name":"For the sauce: ","url":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries#instruction-step-2"},
   {"@type":"HowToStep","text":"Heat a cast iron over high heat with no oil. Resist the urge to break it up immediately &#8211; leave it undisturbed.","name":"For the beef","url":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries#instruction-step-3"},
   {"@type":"HowToStep","text":"Sprinkle the exposed side with the other teaspoon of seasoning. Once it&#8217;s well-browned, remove from heat.","name":"To finish the beef","url":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries#instruction-step-4"},
   {"@type":"HowToStep","text":"Put it all together! The juicy burger crumbles, the ranch fries, the toppings, the house sauce.","name":"Assemble: ","url":"https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries#instruction-step-5"}
  ],
  "prepTime":"PT10M","cookTime":"PT20M","totalTime":"PT30M","recipeYield":["4","4 servings"],
  "recipeCategory":"Dinner","recipeCuisine":"American",
  "nutrition":{"@type":"NutritionInformation","calories":"650","fatContent":"40.1 g"}}
]}
"""#

private let burgerBowlsHTML = """
<html><head>
<link rel="canonical" href="https://pinchofyum.com/burger-bowls-with-house-sauce-and-ranch-fries">
<meta property="og:site_name" content="Pinch of Yum">
<script type="application/ld+json" class="yoast-schema-graph">\(burgerBowlsJSONLD)</script>
</head><body>
<nav><ul><li><a href="/recipes">Recipes</a></li><li><a href="/about">About</a></li></ul></nav>
<article>
<p>Okay, burger bowls. These are what you need:</p>
<ul><li>ground beef</li><li>waffle fries</li><li>a really good house sauce</li></ul>
<h2>Burger Bowls: The Easy Weeknight Dinner</h2>
<p>Serves 99. This is blog prose, not the recipe.</p>

<div class="tasty-recipes tasty-recipes-12345">
 <h2 class="tasty-recipes-title">Burger Bowls with House Sauce and Ranch Fries</h2>
 <div class="tasty-recipes-ingredients">
  <div class="tasty-recipes-ingredients-header">
   <div class="tasty-recipes-ingredients-clipboard-container"><h3>Ingredients</h3></div>
   <div class="tasty-recipes-units-scale-container"><span class="tasty-recipes-scale-container"><span class="tasty-recipes-scale-label">Scale</span><button class="tasty-recipes-scale-button" data-amount="1" type="button">1x</button><button class="tasty-recipes-scale-button" data-amount="2" type="button">2x</button></span></div>
  </div>
  <div data-tasty-recipes-customization="body-color.color">
<p><strong>Burger Bowls:</strong></p>
<ul>
\(cardItem(#"<span class="nutrifox-quantity" data-amount="1">1</span> <span class="nutrifox-unit">lb</span>. <strong>ground beef </strong><em>(85/15 for the juiciest)</em>"#, label: "1 lb. ground beef (85/15 for the juiciest)"))
\(cardItem(#"<span data-amount="2" data-unit="teaspoon">2 teaspoons</span> <strong>burger seasoning</strong> <em>(<span data-amount="1">one teaspoon</span> per side)</em>"#, label: "2 teaspoons burger seasoning"))
\(cardItem("<strong>Shredded lettuce</strong>", label: "Shredded lettuce"))
\(cardItem("<strong>Diced tomatoes</strong>", label: "Diced tomatoes"))
\(cardItem("<strong>Diced burger pickles</strong>", label: "Diced burger pickles"))
</ul>
<p><strong>Ranch Fries:</strong></p>
<ul>
\(cardItem(#"1 <span class="nutrifox-quantity">22</span>&#8211;<span class="nutrifox-unit">ounce</span> bag <strong>frozen waffle fries</strong>"#, label: "1 22-ounce bag frozen waffle fries"))
\(cardItem(#"<span data-amount="3">3 tablespoons</span> <strong>butter</strong>"#, label: "3 tablespoons butter"))
\(cardItem(#"<span class="nutrifox-quantity">1</span> 1-<span class="nutrifox-unit">ounce</span><strong> packet ranch seasoning mix </strong><em>(or 3 tablespoons)</em>"#, label: "1 1-ounce packet ranch seasoning mix"))
</ul>
<p><strong>House Sauce:</strong></p>
<ul>
\(cardItem(#"<span data-amount="0.5">1/2 cup</span> <strong>mayo</strong>"#, label: "1/2 cup mayo"))
\(cardItem(#"<span data-amount="2">2 tablespoons</span> <strong>ketchup</strong>"#, label: "2 tablespoons ketchup"))
\(cardItem(#"<span data-amount="1">1 teaspoon</span> <strong>horseradish</strong>"#, label: "1 teaspoon horseradish"))
\(cardItem(#"<span data-amount="1">1 teaspoon</span> <strong>Worcestershire</strong>"#, label: "1 teaspoon Worcestershire"))
\(cardItem(#"<span data-amount="0.5">1/2 teaspoon</span> <strong>paprika</strong>"#, label: "1/2 teaspoon paprika"))
\(cardItem(#"<span data-amount="1">1</span> clove <strong>grated garlic</strong>"#, label: "1 clove grated garlic"))
</ul>
  </div>
 </div>
 <div class="tasty-recipes-instructions">
  <div class="tasty-recipes-instructions-header"><h3>Instructions</h3></div>
  <div><ol>
<li id="instruction-step-1"><strong>For the ranch fries:</strong> Bake the fries according to package directions. Toss with butter and ranch seasoning.<p><img src="https://pinchofyum.com/content/uploads/Ranch-Fries.jpg" alt="Waffle fries on a sheet pan."></p></li>
<li id="instruction-step-2"><strong>For the sauce: </strong>Whisk your sauce. Taste and season with salt. Or, use a store-bought burger sauce!</li>
<li id="instruction-step-3"><strong>For the beef: </strong>Heat a cast iron over high heat with no oil.</li>
<li id="instruction-step-4"><strong>To finish the beef: </strong>Sprinkle the exposed side with the other teaspoon of seasoning.</li>
<li id="instruction-step-5"><strong>Assemble: </strong>Put it all together!</li>
  </ol></div>
 </div>
 <div class="tasty-recipes-notes">
  <h3>Notes</h3>
  <div class="tasty-recipes-notes-body">
<p><strong>Burger Seasoning</strong>: <a href="https://example.com/seasoning">This is the one</a> I&#8217;ve been using!</p>
<p><strong>About the beef:</strong> The goal is juicy, medium-big chunks with a nice golden brown crust.</p>
<p><strong>About the pan:</strong> You can use a different type of pan; cast iron gets very hot.</p>
  </div>
 </div>
 <div class="tasty-recipes-other-details"><ul><li class="category">Category: Dinner</li><li class="cuisine">Cuisine: American</li></ul></div>
 <div class="tasty-recipes-nutrifox"><ul><li>Calories: 650</li><li>Fat: 40.1 g</li></ul></div>
</div>
</article>
<section id="comments"><ol class="comment-list">
<li class="comment"><p>For the sauce: I added sriracha and it was amazing!</p></li>
<li class="comment"><p>Made this twice, 10/10.</p></li>
</ol></section>
</body></html>
"""

private func importedBurgerBowls() throws -> ImportDraft {
    guard case .recipe(let draft) = RecipeLinkImporter.result(fromHTML: burgerBowlsHTML, enteredURL: burgerBowlsURL) else {
        Issue.record("Expected a single recipe")
        throw CancellationError()
    }
    return draft
}

private func makeContainer() throws -> ModelContainer {
    try ModelContainer(
        for: Recipe.self, Cook.self, RecipeVersion.self, RecipeSource.self, Dish.self,
        IngredientSection.self, Ingredient.self, InstructionSection.self, InstructionStep.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
}

// MARK: - Pinch of Yum regression

@MainActor
struct BurgerBowlsRegressionTests {

    @Test func reviewShowsEditableComponentHeadings() throws {
        let draft = try importedBurgerBowls()
        #expect(draft.title == "Burger Bowls with House Sauce and Ranch Fries")
        #expect(draft.ingredients.hasPrefix("Burger Bowls:\n1 lb. ground beef (85/15 for the juiciest)\n"))
        #expect(draft.ingredients.contains("Diced burger pickles\nRanch Fries:\n1 22-ounce bag frozen waffle fries"))
        #expect(draft.ingredients.contains("(or 3 tablespoons)\nHouse Sauce:\n1/2 cup mayo"))
        // Ingredient wording comes from JSON-LD, not the card's HTML ("22–ounce").
        #expect(!draft.ingredients.contains("22–ounce"))
    }

    @Test func savedRecipeHasThreeIngredientSectionsInOrder() throws {
        let container = try makeContainer()
        let version = try #require(try importedBurgerBowls().saveAsNewRecipe(in: container.mainContext).currentVersion)

        let sections = version.sortedIngredientSections
        #expect(sections.map(\.title) == ["Burger Bowls", "Ranch Fries", "House Sauce"])
        #expect(sections.map { $0.sortedIngredients.count } == [5, 3, 6])

        func lines(_ index: Int) -> [String] { sections[index].sortedIngredients.map(\.rawText) }
        #expect(lines(0).first == "1 lb. ground beef (85/15 for the juiciest)")
        #expect(lines(0).last == "Diced burger pickles")
        #expect(lines(1).first == "1 22-ounce bag frozen waffle fries")
        #expect(lines(2).first == "1/2 cup mayo")
        #expect(lines(2).last == "1 clove grated garlic")

        // Each ingredient appears exactly once, in source order.
        let all = version.allIngredients.map(\.rawText)
        #expect(all.count == 14)
        #expect(Set(all).count == 14)
        // 3C ingredient parsing is unchanged.
        #expect(sections[2].sortedIngredients[0].normalizedUnit == "cup")
        #expect(sections[2].sortedIngredients[0].name == "mayo")
    }

    @Test func instructionPhasesAreKeptInOrderWithAllWording() throws {
        let draft = try importedBurgerBowls()
        let container = try makeContainer()
        let version = try #require(draft.saveAsNewRecipe(in: container.mainContext).currentVersion)

        let phases = version.sortedInstructionSections
        #expect(phases.map(\.title) == ["For the ranch fries", "For the sauce", "For the beef", "To finish the beef", "Assemble"])
        #expect(phases.map { $0.sortedSteps.count } == [1, 1, 1, 1, 1])
        // No step wording is lost (entities decoded, nothing else changed).
        #expect(phases[1].sortedSteps[0].text == "Whisk your sauce. Taste and season with salt. Or, use a store-bought burger sauce!")
        #expect(phases[2].sortedSteps[0].text.contains("break it up immediately – leave it undisturbed"))
        #expect(phases[3].sortedSteps[0].text.contains("Once it’s well-browned, remove from heat."))
        #expect(phases[4].sortedSteps[0].text.hasPrefix("Put it all together!"))
        // The phase and its step stay together, in order, in the text the user reviews.
        #expect(draft.instructions.contains("For the sauce:\nWhisk your sauce."))
    }

    @Test func notesGoToRecipeNotesOnly() throws {
        let draft = try importedBurgerBowls()
        #expect(draft.notes.contains("About the beef: The goal is juicy"))
        #expect(draft.notes.contains("About the pan:"))
        #expect(draft.notes.contains("Burger Seasoning: This is the one I’ve been using!"))
        for leak in ["About the pan", "golden brown crust", "This is the one"] {
            #expect(!draft.ingredients.contains(leak))
            #expect(!draft.instructions.contains(leak))
        }
    }

    @Test func nothingElseLeaksIn() throws {
        let draft = try importedBurgerBowls()
        let recipeText = draft.ingredients + "\n" + draft.instructions
        // Nutrition, card details, article prose and its list, comments, the menu.
        for leak in ["Calories", "650", "Category", "Cuisine", "blog prose", "a really good house sauce",
                     "Easy Weeknight", "sriracha", "10/10", "About"] {
            #expect(!recipeText.contains(leak), "Unexpected \(leak) in the recipe")
        }
        #expect(!draft.ingredients.contains("Ingredients"))
        #expect(!draft.ingredients.contains("Scale"))
        #expect(draft.details.yieldPreview?.text == "Serves 4")
    }

    @Test func userEditsToHeadingsDuringReviewAreWhatGetsSaved() throws {
        var draft = try importedBurgerBowls()
        // Rename one component and delete another's heading.
        draft.ingredients = draft.ingredients
            .replacingOccurrences(of: "Ranch Fries:\n", with: "Fries:\n")
            .replacingOccurrences(of: "House Sauce:\n", with: "")

        let container = try makeContainer()
        let version = try #require(draft.saveAsNewRecipe(in: container.mainContext).currentVersion)
        let sections = version.sortedIngredientSections
        #expect(sections.map(\.title) == ["Burger Bowls", "Fries"])
        #expect(sections.map { $0.sortedIngredients.count } == [5, 9])
    }
}

// MARK: - Staying flat without evidence

struct RecipeCardFallbackTests {

    private let lines = ["2 cups flour", "1 tsp salt", "3 eggs"]

    private func recipePage(card: String) -> String {
        let json = #"{"@type":"Recipe","name":"Pasta","recipeIngredient":["2 cups flour","1 tsp salt","3 eggs"],"recipeInstructions":["Mix.","Knead."]}"#
        return #"<html><head><script type="application/ld+json">\#(json)</script></head><body>\#(card)</body></html>"#
    }

    private func ingredients(card: String) throws -> String {
        guard case .recipe(let draft) = RecipeLinkImporter.result(
            fromHTML: recipePage(card: card), enteredURL: URL(string: "https://example.com/pasta")!
        ) else {
            Issue.record("Expected a recipe")
            throw CancellationError()
        }
        return draft.ingredients
    }

    @Test func flatCardStaysFlat() throws {
        let card = "<div class=\"wprm-recipe\"><h3>Ingredients</h3><ul><li>2 cups flour</li><li>1 tsp salt</li><li>3 eggs</li></ul></div>"
        #expect(try ingredients(card: card) == "2 cups flour\n1 tsp salt\n3 eggs")
    }

    @Test func wprmStyleGroupsAreRecovered() throws {
        let card = """
        <div class="wprm-recipe-ingredient-group"><h4 class="wprm-recipe-group-name">Dough</h4>
        <ul class="wprm-recipe-ingredients"><li class="wprm-recipe-ingredient">▢ 2 cups flour</li><li class="wprm-recipe-ingredient">▢ 1 tsp salt</li></ul></div>
        <div class="wprm-recipe-ingredient-group"><h4 class="wprm-recipe-group-name">Egg wash</h4>
        <ul class="wprm-recipe-ingredients"><li class="wprm-recipe-ingredient">▢ 3 eggs</li></ul></div>
        """
        #expect(try ingredients(card: card) == "Dough:\n2 cups flour\n1 tsp salt\nEgg wash:\n3 eggs")
    }

    @Test func splitListsWithoutHeadingsStayFlat() throws {
        let card = "<ul><li>2 cups flour</li><li>1 tsp salt</li></ul><ul><li>3 eggs</li></ul>"
        #expect(try ingredients(card: card) == "2 cups flour\n1 tsp salt\n3 eggs")
    }

    @Test func proseBetweenListsIsNotAHeading() throws {
        let card = "<p><strong>Dough</strong></p><ul><li>2 cups flour</li><li>1 tsp salt</li></ul><p>Then, in another bowl, beat these.</p><ul><li>3 eggs</li></ul>"
        #expect(try ingredients(card: card) == "2 cups flour\n1 tsp salt\n3 eggs")
    }

    @Test func listsThatDontMatchTheRecipeStayFlat() throws {
        let card = "<p><strong>Dough</strong></p><ul><li>2 cups bread flour</li><li>1 tsp salt</li></ul><p><strong>Wash</strong></p><ul><li>3 eggs</li></ul>"
        #expect(try ingredients(card: card) == "2 cups flour\n1 tsp salt\n3 eggs")
    }
}

// MARK: - Explicit vs. guessed headings

@MainActor
struct SectionHeadingTests {

    @Test func explicitHeadingsSkipTheFreeTextGuess() {
        let text = "Step 1: The Dough:\n2 cups flour"
        // The free-text guess rejects it (digits) …
        #expect(RecipeTextStructurer.groups(from: text).map(\.title) == [nil])
        // … but a heading the source supplied is kept.
        let explicit = RecipeTextStructurer.groups(from: text, explicitHeadings: ["Step 1: The Dough:"])
        #expect(explicit.map(\.title) == ["Step 1: The Dough"])
        #expect(explicit[0].lines == ["2 cups flour"])
    }

    @Test func jsonLDSectionWithDigitsSurvivesToSave() throws {
        let json = #"{"@type":"Recipe","name":"Pie","recipeIngredient":["1 crust"],"recipeInstructions":[{"@type":"HowToSection","name":"Step 1: Make 2 crusts","itemListElement":[{"@type":"HowToStep","text":"Roll out the dough."}]}]}"#
        let html = #"<script type="application/ld+json">\#(json)</script>"#
        guard case .recipe(let draft) = RecipeLinkImporter.result(fromHTML: html, enteredURL: URL(string: "https://example.com/pie")!) else {
            Issue.record("Expected a recipe")
            return
        }
        let container = try makeContainer()
        let version = try #require(draft.saveAsNewRecipe(in: container.mainContext).currentVersion)
        #expect(version.sortedInstructionSections.map(\.title) == ["Step 1: Make 2 crusts"])
    }

    @Test func nestedGroupsBecomeReadableTitles() throws {
        let json = #"{"@type":"Recipe","name":"Cake","recipeInstructions":["Bake."],"recipeIngredient":[{"@type":"ItemList","name":"Cake","itemListElement":["2 cups flour",{"@type":"ItemList","name":"Chocolate Frosting","itemListElement":["1 cup sugar"]}]},"Sprinkles"]}"#
        let html = #"<script type="application/ld+json">\#(json)</script>"#
        guard case .recipe(let draft) = RecipeLinkImporter.result(fromHTML: html, enteredURL: URL(string: "https://example.com/cake")!) else {
            Issue.record("Expected a recipe")
            return
        }
        #expect(draft.ingredients == "Cake:\n2 cups flour\nCake – Chocolate Frosting:\n1 cup sugar\nSprinkles")
        let groups = RecipeTextStructurer.groups(from: draft.ingredients, explicitHeadings: draft.explicitSectionHeadings)
        #expect(groups.map(\.title) == ["Cake", "Cake – Chocolate Frosting"])
        // Text can't mark a return to "no section", so a trailing ungrouped line
        // joins the last section — it's kept, not dropped.
        #expect(groups.map(\.lines) == [["2 cups flour"], ["1 cup sugar", "Sprinkles"]])
    }

    @Test func stepNamesThatAreNotPhasesAreIgnored() {
        #expect(SchemaRecipeDecoder.stepLabel("Step 2", text: "Mix it.") == nil)
        #expect(SchemaRecipeDecoder.stepLabel("Preheat the oven", text: "Preheat the oven to 400°F.") == nil)
        #expect(SchemaRecipeDecoder.stepLabel("Mix everything together and bake until golden.", text: "x") == nil)
        #expect(SchemaRecipeDecoder.stepLabel("For the sauce:\u{00A0}", text: "Whisk your sauce.") == "For the sauce")
    }
}

// MARK: - Inline phase labels in free text

struct InstructionPhaseTests {

    @Test func consistentLeadingLabelsBecomePhases() {
        let text = "1. For the sauce: Whisk your sauce. Taste and season with salt.\n2. For the beef: Sear it hard.\n3. Serve right away."
        let sections = RecipeTextStructurer.stepSections(from: text)
        #expect(sections.map(\.title) == ["For the sauce", "For the beef"])
        #expect(sections[0].steps[0].text == "Whisk your sauce. Taste and season with salt.")
        // The source line is kept verbatim.
        #expect(sections[0].steps[0].rawText == "1. For the sauce: Whisk your sauce. Taste and season with salt.")
        // An unlabeled step stays with the phase before it.
        #expect(sections[1].steps.map(\.text) == ["Sear it hard.", "Serve right away."])
    }

    @Test func aSingleColonIsNotAPhase() {
        let text = "Preheat the oven.\nNote: don't overmix.\nBake at 350°F: about 20 minutes.\nFor the glaze: whisk it."
        let sections = RecipeTextStructurer.stepSections(from: text)
        #expect(sections.map(\.title) == [nil])
        #expect(sections[0].steps.map(\.text) == text.components(separatedBy: "\n"))
    }

    @Test func recipeDetailShowsPhaseHeadingsUnnumbered() {
        let items = RecipeTextView.stepItems(from: "For the sauce: Whisk.\nAssemble: Put it together.")
        #expect(items.map(\.number) == [nil, 1, nil, 2])
        #expect(items.map(\.text) == ["For the sauce:", "Whisk.", "Assemble:", "Put it together."])
    }
}
