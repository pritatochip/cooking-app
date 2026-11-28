//
//  RecipeParsingTests.swift
//  CookingAppTests
//
//  Tests for the shared ingredient parser, free-text metadata and notes,
//  and structured ingredients built when a recipe is saved.
//  Everything runs in memory; no app data is touched.
//

import Foundation
import SwiftData
import Testing
@testable import CookingApp

// MARK: - Ingredient lines

struct IngredientParserTests {

    @Test func cupsOfFlour() {
        let parsed = IngredientParser.parse("2 cups all-purpose flour")
        #expect(parsed.quantity == 2)
        #expect(parsed.quantityUpper == nil)
        #expect(parsed.quantityText == "2")
        #expect(parsed.unitText == "cups")
        #expect(parsed.normalizedUnit == "cup")
        #expect(parsed.name == "all-purpose flour")
        #expect(parsed.preparation == nil)
    }

    @Test(arguments: [
        ("1 1/2 cups flour", 1.5, "1 1/2"),
        ("1½ cups flour", 1.5, "1½"),
        ("1 ½ cups flour", 1.5, "1 ½"),
        ("½ tsp salt", 0.5, "½"),
        ("1/2 tsp salt", 0.5, "1/2"),
        ("1.5 cups flour", 1.5, "1.5"),
        ("about 2 cups stock", 2, "about 2"),
    ])
    func quantities(line: String, quantity: Double, written: String) {
        let parsed = IngredientParser.parse(line)
        #expect(parsed.quantity == quantity)
        #expect(parsed.quantityText == written)
    }

    @Test func halfTeaspoonSalt() {
        let parsed = IngredientParser.parse("½ tsp salt")
        #expect(parsed.normalizedUnit == "teaspoon")
        #expect(parsed.name == "salt")
    }

    @Test func rangeWithPreparation() {
        let parsed = IngredientParser.parse("2–3 tbsp butter, softened")
        #expect(parsed.quantity == 2)
        #expect(parsed.quantityUpper == 3)
        #expect(parsed.quantityText == "2–3")
        #expect(parsed.unitText == "tbsp")
        #expect(parsed.normalizedUnit == "tablespoon")
        #expect(parsed.name == "butter")
        #expect(parsed.preparation == "softened")
    }

    @Test func otherRanges() {
        #expect(IngredientParser.parse("2-3 cups water").quantityUpper == 3)
        let fractions = IngredientParser.parse("1/4 to 1/2 tsp cayenne")
        #expect(fractions.quantity == 0.25)
        #expect(fractions.quantityUpper == 0.5)
        #expect(fractions.quantityText == "1/4 to 1/2")
    }

    @Test func garlicCloves() {
        let parsed = IngredientParser.parse("2 cloves garlic, minced")
        #expect(parsed.quantity == 2)
        #expect(parsed.normalizedUnit == "clove")
        #expect(parsed.name == "garlic")
        #expect(parsed.preparation == "minced")
    }

    @Test func eggsHaveNoUnit() {
        let parsed = IngredientParser.parse("3 eggs")
        #expect(parsed.quantity == 3)
        #expect(parsed.unitText == nil)
        #expect(parsed.normalizedUnit == nil)
        #expect(parsed.name == "eggs")
        // A size word isn't a unit.
        #expect(IngredientParser.parse("2 large eggs").name == "large eggs")
    }

    @Test func toTasteAndForServing() {
        let salt = IngredientParser.parse("salt to taste")
        #expect(salt.quantity == nil)
        #expect(salt.name == "salt")
        #expect(salt.preparation == "to taste")

        let parsley = IngredientParser.parse("parsley, for serving")
        #expect(parsley.name == "parsley")
        #expect(parsley.preparation == "for serving")

        // Capitalization is kept as written.
        #expect(IngredientParser.parse("Fresh parsley, for serving").name == "Fresh parsley")
        #expect(IngredientParser.parse("Salt to taste").name == "Salt")
    }

    @Test func preparationNotes() {
        #expect(IngredientParser.parse("1 onion, finely chopped").preparation == "finely chopped")
        #expect(IngredientParser.parse("2 cups flour, plus more for dusting").preparation == "plus more for dusting")
        #expect(IngredientParser.parse("1 cup sugar, divided").preparation == "divided")
        #expect(IngredientParser.parse("2 tbsp parsley (optional)").preparation == "optional")
    }

    @Test func commasThatArePartOfTheName() {
        let parsed = IngredientParser.parse("4 chicken thighs, bone-in, skin-on")
        #expect(parsed.name == "chicken thighs, bone-in, skin-on")
        #expect(parsed.preparation == nil)
    }

    @Test func attachedAndCommonUnits() {
        let grams = IngredientParser.parse("200g flour")
        #expect(grams.quantity == 200)
        #expect(grams.unitText == "g")
        #expect(grams.normalizedUnit == "gram")
        #expect(IngredientParser.parse("1 Tbsp. honey").normalizedUnit == "tablespoon")
        #expect(IngredientParser.parse("8 oz cream cheese").normalizedUnit == "ounce")
        #expect(IngredientParser.parse("1 lb ground beef").normalizedUnit == "pound")
        #expect(IngredientParser.parse("500 ml milk").normalizedUnit == "milliliter")
        #expect(IngredientParser.parse("1 can chickpeas").normalizedUnit == "can")
        #expect(IngredientParser.parse("2 cups of flour").name == "flour")
    }

    @Test func unfamiliarWordsAreNotUnits() {
        let parsed = IngredientParser.parse("2 handfuls spinach")
        #expect(parsed.normalizedUnit == "handful")
        let unknown = IngredientParser.parse("2 knobs ginger")
        #expect(unknown.unitText == nil)
        #expect(unknown.name == "knobs ginger")
    }

    @Test func numbersThatAreNotAmounts() {
        #expect(IngredientParser.parse("9-inch pie crust").quantity == nil)
        #expect(IngredientParser.parse("9-inch pie crust").name == "9-inch pie crust")
        #expect(IngredientParser.parse("7UP soda").quantity == nil)
        #expect(IngredientParser.parse("2% milk").quantity == nil)
    }

    @Test func complexLinesAreParsedOnlyWhereClearlyCorrect() {
        // Two separate measurements: nothing is parsed (the raw line is kept on save).
        #expect(IngredientParser.parse("1 cup plus 2 tbsp flour") == .empty)
        #expect(IngredientParser.parse("1 tsp vanilla, plus 1/2 tsp for the glaze") == .empty)

        // A bracketed alternate measurement or size doesn't hide the main one.
        let butter = IngredientParser.parse("½ cup (113 g) butter")
        #expect(butter.quantity == 0.5)
        #expect(butter.normalizedUnit == "cup")
        #expect(butter.name == "butter")

        let tomatoes = IngredientParser.parse("1 (14-ounce) can tomatoes")
        #expect(tomatoes.quantity == 1)
        #expect(tomatoes.normalizedUnit == "can")
        #expect(tomatoes.name == "tomatoes")
    }
}

// MARK: - Structured ingredients on save

@MainActor
struct StructuredIngredientTests {

    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(
            for: Recipe.self, Cook.self, RecipeVersion.self, RecipeSource.self, Dish.self,
            IngredientSection.self, Ingredient.self, InstructionSection.self, InstructionStep.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    @Test func sectionedIngredientsAreParsedPerSection() throws {
        let container = try makeContainer()
        let text = "For the dough:\n2 cups flour\n1 tsp salt\nFilling:\n3 apples\n1 cup plus 2 tbsp sugar"
        let recipe = Recipe(title: "Pie", ingredients: text, instructions: "Bake.")
        container.mainContext.insert(recipe)
        recipe.createFirstVersionIfNeeded(in: container.mainContext)
        let version = try #require(recipe.currentVersion)

        let sections = version.sortedIngredientSections
        #expect(sections.map(\.title) == ["For the dough", "Filling"])
        #expect(sections.map { $0.sortedIngredients.map(\.rawText) } == [["2 cups flour", "1 tsp salt"], ["3 apples", "1 cup plus 2 tbsp sugar"]])

        let flour = sections[0].sortedIngredients[0]
        #expect(flour.quantity == 2)
        #expect(flour.normalizedUnit == "cup")
        #expect(flour.name == "flour")
        #expect(sections[1].sortedIngredients[0].name == "apples")

        // The complex line survives unchanged, with nothing guessed.
        let complex = sections[1].sortedIngredients[1]
        #expect(complex.rawText == "1 cup plus 2 tbsp sugar")
        #expect(!complex.hasAnyParsedValue)
        // The source text is untouched.
        #expect(version.ingredients == text)
    }

    @Test func formatOneStructureIsUpgradedOnceWithoutDuplicates() throws {
        let container = try makeContainer()
        let context = container.mainContext
        let version = RecipeVersion(versionNumber: 1, ingredients: "2 cups flour\n3 eggs", instructions: "Mix.")
        context.insert(version)

        // Structure as an earlier build saved it: raw lines only, format 1.
        let section = IngredientSection(sortIndex: 0)
        context.insert(section)
        section.version = version
        for (index, line) in ["2 cups flour", "3 eggs"].enumerated() {
            let ingredient = Ingredient(sortIndex: index, rawText: line)
            context.insert(ingredient)
            ingredient.section = section
        }
        // A field someone already filled in must not be overwritten.
        section.sortedIngredients[1].name = "farm eggs"
        version.structureFormat = 1

        #expect(version.buildStructureFromTextIfNeeded(in: context))
        #expect(version.structureFormat == RecipeVersion.currentStructureFormat)
        #expect(version.ingredientSections.count == 1)
        #expect(version.allIngredients.count == 2)
        #expect(version.allIngredients[0].quantity == 2)
        #expect(version.allIngredients[0].name == "flour")
        #expect(version.allIngredients[1].name == "farm eggs")
        #expect(version.allIngredients[1].quantity == nil)

        // Running again (e.g. the next launch) changes nothing.
        #expect(!version.buildStructureFromTextIfNeeded(in: context))
        #expect(version.allIngredients.count == 2)
    }

    @Test func pastedRecipeReviewedAndSaved() throws {
        let pasted = """
        Chocolate Chip Cookies

        Serves 12

        Prep Time: 20 minutes

        Cook Time: 12 minutes

        Ingredients

        For the dough:

        1 1/2 cups all-purpose flour

        1/2 tsp baking soda

        1/2 cup butter, softened

        1 cup chocolate chips

        Instructions

        1. Cream the butter.

        2. Add the dry ingredients.

        3. Fold in the chocolate chips.

        Notes

        The dough can be refrigerated overnight.
        """
        var draft = ImportDraft.fromText(pasted, method: .pastedText)

        // What Review Recipe shows.
        #expect(draft.title == "Chocolate Chip Cookies")
        #expect(draft.details.yieldPreview?.text == "Serves 12")
        #expect(draft.details.prepTimeMinutes == 20)
        #expect(draft.details.cookTimeMinutes == 12)
        #expect(draft.details.totalTimeMinutes == nil)
        #expect(draft.ingredients == "For the dough:\n1 1/2 cups all-purpose flour\n1/2 tsp baking soda\n1/2 cup butter, softened\n1 cup chocolate chips")
        #expect(draft.instructions == "1. Cream the butter.\n2. Add the dry ingredients.\n3. Fold in the chocolate chips.")
        #expect(draft.notes == "The dough can be refrigerated overnight.")

        // The user edits a line during review; the edited line is what gets parsed.
        draft.ingredients = draft.ingredients.replacingOccurrences(
            of: "1 1/2 cups all-purpose flour", with: "2 1/2 cups bread flour"
        )

        let container = try makeContainer()
        let recipe = draft.saveAsNewRecipe(in: container.mainContext)
        let version = try #require(recipe.currentVersion)

        #expect(version.notes == "The dough can be refrigerated overnight.")
        #expect(version.yieldDisplay?.text == "Serves 12")
        #expect(version.sortedIngredientSections.map(\.title) == ["For the dough"])

        let ingredients = version.allIngredients
        #expect(ingredients.map(\.rawText) == ["2 1/2 cups bread flour", "1/2 tsp baking soda", "1/2 cup butter, softened", "1 cup chocolate chips"])
        #expect(ingredients[0].quantity == 2.5)
        #expect(ingredients[0].name == "bread flour")
        #expect(ingredients[1].normalizedUnit == "teaspoon")
        #expect(ingredients[2].preparation == "softened")
        #expect(ingredients[3].name == "chocolate chips")
        #expect(version.allSteps.map(\.text) == ["Cream the butter.", "Add the dry ingredients.", "Fold in the chocolate chips."])
    }
}

// MARK: - Free-text details and notes

struct RecipeTextMetadataTests {

    private func metadata(_ line: String) -> RecipeTextParser.Metadata {
        RecipeTextParser.parse("Lemon Bars\n\(line)\nIngredients\n1 cup flour\nInstructions\nBake it.").metadata
    }

    @Test func yields() {
        #expect(metadata("Serves 4").yieldText == "Serves 4")
        #expect(metadata("Servings: 6").yieldText == "Servings: 6")
        #expect(metadata("Yield: 12 cookies").yieldText == "Yield: 12 cookies")
        #expect(metadata("Makes 1 loaf").yieldText == "Makes 1 loaf")
        // Wording that only starts like a yield isn't one.
        #expect(metadata("Makes a great snack").yieldText == nil)
    }

    @Test func times() {
        #expect(metadata("Prep Time: 15 minutes").prepTimeMinutes == 15)
        #expect(metadata("Cook Time: 45 minutes").cookTimeMinutes == 45)
        #expect(metadata("Total Time: 1 hr").totalTimeMinutes == 60)
        let chill = metadata("Chill Time: 30 minutes")
        #expect(chill.additionalTimeMinutes == 30)
        #expect(chill.additionalTimeLabel == "Chill")
        #expect(metadata("Rest: 20 min").additionalTimeLabel == "Rest")
        let combined = metadata("Prep: 10 mins | Cook: 1 hour 5 minutes")
        #expect(combined.prepTimeMinutes == 10)
        #expect(combined.cookTimeMinutes == 65)
    }

    @Test func detailsInsideSentencesAreNotExtracted() {
        #expect(metadata("Bake 30 minutes until golden").isEmpty)
        #expect(metadata("Prep time depends on your oven").isEmpty)
    }

    @Test func freeTextYieldsFillTheDraft() {
        let draft = ImportDraft.fromText("Bread\nYield: 12 cookies\nTotal Time: 1 hr\nIngredients\n3 cups flour\nInstructions\nBake.", method: .pastedText)
        #expect(draft.details.yieldKind == .makes)
        #expect(draft.details.yieldPreview?.text == "Makes 12 cookies")
        #expect(draft.details.importedYield?.text == "Yield: 12 cookies")
        #expect(draft.details.totalTimeMinutes == 60)
    }

    @Test func notesSectionsAreKept() {
        let parsed = RecipeTextParser.parse("Cookies\nIngredients\n1 cup flour\nInstructions\nBake.\nNotes:\nThe dough can be chilled overnight.")
        #expect(parsed.notes == "The dough can be chilled overnight.")
        #expect(parsed.instructions == ["Bake."])

        let labeled = RecipeTextParser.parse("Soup\nIngredients\n1 onion\nInstructions\nSimmer.\nTips: Use homemade stock.\nStorage\nKeeps 3 days.")
        #expect(labeled.notes == "Tips:\nUse homemade stock.\n\nStorage:\nKeeps 3 days.")
    }
}
