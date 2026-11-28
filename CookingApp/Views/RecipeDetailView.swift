//
//  RecipeDetailView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A recipe presented like a cookbook page, with tabs for the recipe itself,
/// its cooking history, and (for people who care) its versions.
struct RecipeDetailView: View {
    let recipe: Recipe

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    /// The three parts of the page. Recipe is the default.
    private enum Pane: String, CaseIterable, Identifiable {
        case recipe = "Recipe"
        case history = "History"
        case versions = "Versions"
        var id: Self { self }
    }

    @State private var pane: Pane = .recipe
    @State private var isShowingLogCook = false
    @State private var isShowingEditRecipe = false
    @State private var isShowingDeleteConfirmation = false
    /// The cook whose edit sheet is open, if any.
    @State private var cookBeingEdited: Cook?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header

                Picker("Section", selection: $pane) {
                    ForEach(Pane.allCases) { pane in
                        Text(pane.rawValue).tag(pane)
                    }
                }
                .pickerStyle(.segmented)

                switch pane {
                case .recipe:
                    recipePane
                case .history:
                    historyPane
                case .versions:
                    VersionHistoryList(recipe: recipe)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .appScreenBackground()
        .navigationTitle(recipe.title)
        .navigationBarTitleDisplayMode(.inline)
        // The page already shows the title large; avoid repeating it in the bar.
        // (The title is still used for the back button and accessibility.)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") {
                    isShowingEditRecipe = true
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("More", systemImage: "ellipsis") {
                    Button("Delete Recipe", systemImage: "trash", role: .destructive) {
                        isShowingDeleteConfirmation = true
                    }
                }
            }
        }
        .sheet(isPresented: $isShowingLogCook) {
            // "I Made This": the same posting flow, already knowing the recipe and version.
            AddToFeedView(recipe: recipe)
        }
        .sheet(isPresented: $isShowingEditRecipe) {
            RecipeFormView(recipe: recipe)
        }
        .sheet(item: $cookBeingEdited) { cook in
            CookFormView(cook: cook)
        }
        .confirmationDialog(
            "Delete \"\(recipe.title)\"?",
            isPresented: $isShowingDeleteConfirmation,
            titleVisibility: .visible
        ) {
            Button("Delete Recipe", role: .destructive) {
                deleteRecipe()
            }
        } message: {
            Text("This will permanently delete the recipe and its entire cooking history, including photos.")
        }
    }

    // MARK: Header

    /// Photo (if any), title, provenance, and a quiet summary line.
    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let photoFilename = recipe.latestPhotoFilename {
                CookPhotoView(filename: photoFilename, cornerRadius: 20)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(recipe.title)
                    .font(.appLargeTitle)
                    .accessibilityAddTraits(.isHeader)

                SourceAttributionView(recipe: recipe)

                let details = [recipe.cookedCountText, recipe.versionLabel].compactMap { $0 }
                if !details.isEmpty {
                    Text(details.joined(separator: " · "))
                        .font(.appSubheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .multilineTextAlignment(.leading)
            // Lines up with Ingredients and Instructions instead of sizing to its text.
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, 8)
    }

    // MARK: Panes

    private var recipePane: some View {
        VStack(alignment: .leading, spacing: 28) {
            // Yield and times, only when known.
            if let version = recipe.currentVersion {
                RecipeMetadataView(version: version)
            }
            madeThisButton
            RecipeTextView(
                ingredients: recipe.displayIngredients,
                instructions: recipe.displayInstructions
            )
            RecipeNotesView(notes: recipe.currentVersion?.notes)
        }
    }

    @ViewBuilder
    private var historyPane: some View {
        let cooks = recipe.cooksNewestFirst
        if cooks.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("You haven't cooked this yet.")
                        .font(.appHeading)
                    Text("Each time you make it, it'll show up here with your photo, rating, and note.")
                        .font(.appBody)
                        .foregroundStyle(.secondary)
                }
                madeThisButton
            }
        } else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(cooks) { cook in
                    Button {
                        cookBeingEdited = cook
                    } label: {
                        CookEntryView(cook: cook, style: .history)
                            .padding(.vertical, 18)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if cook != cooks.last {
                        Divider()
                    }
                }
            }
        }
    }

    private var madeThisButton: some View {
        Button {
            isShowingLogCook = true
        } label: {
            Label("I Made This", systemImage: "frying.pan")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    /// Returns to the library, then deletes the recipe, its cooks, and their photos.
    private func deleteRecipe() {
        dismiss()
        modelContext.deleteRecipe(recipe)
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = container.mainContext
    let recipe = Recipe(
        title: "Spaghetti Carbonara",
        sourceURL: "https://www.example.com/carbonara",
        ingredients: "200 g spaghetti\n2 eggs\n50 g pecorino\n100 g guanciale\nBlack pepper",
        instructions: "1. Cook the pasta.\n2. Crisp the guanciale.\n3. Toss everything with the eggs and cheese off the heat."
    )
    context.insert(recipe)
    recipe.createFirstVersionIfNeeded(in: context)
    recipe.currentVersion?.apply(RecipeDetailsDraft(yieldAmountText: "4", prepTimeMinutes: 20, cookTimeMinutes: 35))
    recipe.createSourceIfNeeded(in: context, importMethod: "manual")
    context.insert(Cook(recipe: recipe, recipeVersion: recipe.currentVersion, rating: 8, note: "Creamy! More pepper next time."))
    return NavigationStack {
        RecipeDetailView(recipe: recipe)
    }
    .modelContainer(container)
}
