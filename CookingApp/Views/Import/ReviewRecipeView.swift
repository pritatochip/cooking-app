//
//  ReviewRecipeView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// The single review-and-save step for every new recipe, typed or imported.
///
/// The top part is the user's recipe (title, ingredients, instructions), fully editable.
/// Below it, kept visibly separate, is where the recipe came from.
struct ReviewRecipeView: View {
    /// Called with the new recipe after it's saved.
    var onSaved: (Recipe) -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var draft: ImportDraft
    @State private var isEditingSource = false

    init(draft: ImportDraft, onSaved: @escaping (Recipe) -> Void) {
        _draft = State(initialValue: draft)
        self.onSaved = onSaved
    }

    private var canSave: Bool {
        ImportDraft.clean(draft.title) != nil
    }

    var body: some View {
        Form {
            if !draft.warnings.isEmpty {
                Section {
                    ForEach(draft.warnings, id: \.self) { warning in
                        Label(warning, systemImage: "exclamationmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            // MARK: The user's recipe
            Section {
                TextField("Title", text: $draft.title, prompt: Text("Recipe name"), axis: .vertical)
                    .font(.title3.weight(.semibold))
                    .fontDesign(.serif)
            } header: {
                Text("Your Recipe")
            }

            Section("Ingredients") {
                TextEditor(text: $draft.ingredients)
                    .frame(minHeight: 140)
            }

            Section {
                TextEditor(text: $draft.instructions)
                    .frame(minHeight: 180)
            } header: {
                Text("Instructions")
            } footer: {
                Text("One ingredient or step per line. Change anything you like — this becomes Version 1 of your recipe.")
            }

            // MARK: Where it came from
            Section {
                VStack(alignment: .leading, spacing: 2) {
                    Text(draft.attributionHeadline)
                        .font(.headline)
                    if let detail = draft.attributionDetail {
                        Text(detail)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)

                DisclosureGroup(
                    draft.isImported ? "Correct Source Details" : "Add Source Details",
                    isExpanded: $isEditingSource
                ) {
                    sourceField("Creator", prompt: "e.g. Claire Saffitz or @bakername", keyPath: \.creatorName)
                    if draft.platformName != nil {
                        sourceField("Platform", prompt: "e.g. Instagram", keyPath: \.platformName)
                    }
                    sourceField("Publication or site", prompt: "e.g. NYT Cooking", keyPath: \.sourceName)
                    sourceField("Original title", prompt: "As it was published", keyPath: \.originalTitle)
                    sourceField("Link", prompt: "https://", keyPath: \.originalURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            } header: {
                Text("Original Source")
            } footer: {
                Text(draft.isImported
                     ? "This describes where the recipe came from. It stays with your recipe, even as you change it."
                     : "If this recipe came from a cookbook, a friend, or a website, you can note it here.")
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

#Preview("Create My Own") {
    NavigationStack {
        ReviewRecipeView(draft: .manual) { _ in }
    }
    .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}
