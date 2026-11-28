//
//  ReviewRecipeView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// The single review-and-save step for every new recipe — typed, linked,
/// read from photos, or pasted.
///
/// The top part is the user's recipe (title, ingredients, instructions), fully editable.
/// Below it, kept visibly separate, is where the recipe came from.
struct ReviewRecipeView: View {
    /// Called with the new recipe after it's saved.
    var onSaved: (Recipe) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var draft: ImportDraft
    @State private var isShowingOriginalText: Bool
    /// The description field only appears when the source provided one.
    private let showsDescription: Bool

    init(draft: ImportDraft, onSaved: @escaping (Recipe) -> Void) {
        _draft = State(initialValue: draft)
        showsDescription = ImportDraft.clean(draft.headnote) != nil
        // If nothing could be sorted into ingredients or steps, open the original
        // text right away so the user can copy from it.
        _isShowingOriginalText = State(
            initialValue: draft.rawText != nil && draft.ingredients.isEmpty && draft.instructions.isEmpty
        )
        self.onSaved = onSaved
    }

    private var canSave: Bool {
        ImportDraft.clean(draft.title) != nil
    }

    var body: some View {
        Form {
            if draft.needsReview || !draft.warnings.isEmpty {
                Section {
                    if draft.needsReview {
                        Label("Some parts of this recipe may need review.", systemImage: "exclamationmark.circle")
                            .font(.subheadline.weight(.medium))
                    }
                    ForEach(draft.warnings, id: \.self) { warning in
                        Text(warning)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // MARK: The user's recipe
            Section {
                TextField("Title", text: $draft.title, prompt: Text("Recipe name"), axis: .vertical)
                    .font(.appTitle3)
            } header: {
                Text("Your Recipe")
            }

            if showsDescription {
                Section("Description") {
                    TextField("Description", text: $draft.headnote, axis: .vertical)
                        .font(.appBody)
                        .lineLimit(2...8)
                }
            }

            Section {
                RecipeDetailsFields(details: $draft.details)
            } header: {
                Text("Servings & Time")
            } footer: {
                Text(draft.isImported
                     ? "Optional. Check these against the original — imports can misread them. Leave Total blank to add up the times."
                     : "Optional. Leave Total blank to add up the times.")
            }

            Section("Ingredients") {
                TextEditor(text: $draft.ingredients)
                    .font(.appBody)
                    .frame(minHeight: 140)
            }

            Section {
                TextEditor(text: $draft.instructions)
                    .font(.appBody)
                    .frame(minHeight: 180)
            } header: {
                Text("Instructions")
            } footer: {
                Text("One ingredient or step per line. A line ending in “:” (like “Sauce:”) starts a section. Change anything you like — this becomes Version 1 of your recipe.")
            }

            Section {
                TextEditor(text: $draft.notes)
                    .font(.appBody)
                    .frame(minHeight: 80)
            } header: {
                Text("Notes")
            } footer: {
                Text("Optional. Tips, storage, or substitutions for the whole recipe.")
            }

            if let rawText = draft.rawText {
                Section {
                    DisclosureGroup("Original extracted text", isExpanded: $isShowingOriginalText) {
                        // A read-only editor so the user can select and copy any part of it.
                        TextEditor(text: .constant(rawText))
                            .font(.appFootnote)
                            .frame(minHeight: 200, maxHeight: 360)
                    }
                } footer: {
                    Text("For reference while you review. Copy anything that was missed into the fields above. A copy is kept with the recipe's source.")
                }
            }

            // MARK: Where it came from
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.attributionHeadline)
                        .font(.appHeading)
                    if let detail = draft.attributionDetail {
                        Text(detail)
                            .font(.appSubheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)

                Picker("Where is this recipe from?", selection: $draft.chosenSourceType) {
                    Text("Not sure").tag(RecipeSourceType?.none)
                    ForEach(RecipeSourceType.userChoices, id: \.self) { type in
                        Text(type.choiceLabel).tag(RecipeSourceType?.some(type))
                    }
                }

                sourceFields
            } header: {
                Text("Original Source")
            } footer: {
                Text(sourceFooter)
            }
        }
        .navigationTitle(draft.isImported ? "Review Recipe" : "New Recipe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    let recipe = draft.saveAsNewRecipe(in: modelContext)
                    onSaved(recipe)
                }
                .disabled(!canSave)
            }
        }
    }

    // MARK: Source details

    /// Optional detail fields, labeled to fit the chosen kind of source.
    @ViewBuilder
    private var sourceFields: some View {
        let type = draft.chosenSourceType

        if draft.usesCreator {
            switch type {
            case .instagram, .tiktok, .youtube:
                sourceField("Username", prompt: "@username", keyPath: \.creatorName)
            case .cookbook:
                sourceField("Author", prompt: "e.g. Claire Saffitz", keyPath: \.creatorName)
            case .friend:
                sourceField("Who", prompt: "e.g. Grandma", keyPath: \.creatorName)
            default:
                sourceField("Creator", prompt: "e.g. Claire Saffitz", keyPath: \.creatorName)
            }
        }
        if draft.usesSourceName {
            switch type {
            case .cookbook:
                sourceField("Cookbook", prompt: "e.g. Dessert Person", keyPath: \.sourceName)
            case .website:
                sourceField("Website", prompt: "e.g. NYT Cooking", keyPath: \.sourceName)
            default:
                sourceField("Source", prompt: "Cookbook, site, or publication", keyPath: \.sourceName)
            }
        }
        if draft.usesOriginalTitle {
            sourceField("Original title", prompt: "As it was published", keyPath: \.originalTitle)
        }
        if draft.usesLink {
            sourceField("Link", prompt: "https://", keyPath: \.originalURL)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private var sourceFooter: String {
        switch draft.importMethod {
        case .link:
            "These details were found on the page. Correct anything that's wrong. They stay with your recipe, even as you change it."
        case .manual:
            "If this recipe came from a cookbook, a friend, or a website, you can note it here."
        case .photoOCR, .screenshotOCR, .pastedText:
            "Optional. Add whatever you know about where this recipe came from — nothing here is filled in automatically."
        }
    }

    /// A labeled text field for an optional source detail. Blank means "not known".
    private func sourceField(
        _ label: String,
        prompt: String,
        keyPath: WritableKeyPath<ImportDraft, String?>
    ) -> some View {
        LabeledContent(label) {
            TextField(
                label,
                text: Binding(
                    get: { draft[keyPath: keyPath] ?? "" },
                    set: { draft[keyPath: keyPath] = $0.isEmpty ? nil : $0 }
                ),
                prompt: Text(prompt)
            )
            .multilineTextAlignment(.trailing)
        }
    }
}

#Preview("Imported") {
    var draft = ImportDraft()
    draft.title = "Chocolate Chip Cookies"
    draft.ingredients = "2 cups flour\n1 cup butter\n1 cup chocolate chips"
    draft.instructions = "Cream butter and sugar.\nAdd flour.\nBake at 350°F for 12 minutes."
    draft.sourceType = .website
    draft.sourceName = "Sally's Baking Addiction"
    draft.originalTitle = "Chocolate Chip Cookies"
    draft.originalURL = "https://sallysbakingaddiction.com/chewy-chocolate-chip-cookies/"
    draft.importMethod = .link
    return NavigationStack {
        ReviewRecipeView(draft: draft) { _ in }
    }
    .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}

#Preview("From Screenshots") {
    let text = """
    bakername
    Brown Butter Chocolate Chip Cookies 🍪
    Ingredients:
    1 cup butter, browned
    2 1/4 cups flour
    1 tsp baking soda
    Method:
    1. Brown the butter and let it cool.
    2. Mix everything together and bake at 350°F for 11 minutes.
    #cookies #baking
    """
    return NavigationStack {
        ReviewRecipeView(draft: .fromText(text, method: .screenshotOCR)) { _ in }
    }
    .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}

#Preview("Create My Own") {
    NavigationStack {
        ReviewRecipeView(draft: .manual) { _ in }
    }
    .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}
