//
//  VersionDetailView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A read-only look at one version of a recipe, with the option to make it current.
struct VersionDetailView: View {
    let recipe: Recipe
    let version: RecipeVersion

    private var isCurrent: Bool {
        version == recipe.currentVersion
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("Version \(version.versionNumber)")
                            .font(.appTitle2)
                        if isCurrent {
                            CurrentBadge()
                        }
                    }

                    VersionSummaryText(version: version)

                    HStack(spacing: 6) {
                        Text(version.createdAt, format: .dateTime.month().day().year())
                        Text("·")
                        Text(version.cookedText)
                    }
                    .font(.appSubheadline)
                    .foregroundStyle(.secondary)
                }

                if isCurrent {
                    Text("This is your current recipe.")
                        .font(.appSubheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Button {
                        // Only changes which version is active.
                        // No versions are deleted or renumbered.
                        recipe.makeCurrent(version)
                    } label: {
                        Text("Use This Version")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }

                RecipeMetadataView(version: version)

                RecipeTextView(ingredients: version.ingredients, instructions: version.instructions)

                RecipeNotesView(notes: version.notes)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .appScreenBackground()
        .navigationTitle("Version \(version.versionNumber)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = container.mainContext
    let recipe = Recipe(title: "Apple Pie", ingredients: "Apples\nSugar", instructions: "Peel apples\nBake 50 min")
    context.insert(recipe)
    recipe.createFirstVersionIfNeeded(in: context)
    let first = recipe.currentVersion!
    recipe.createNewVersion(
        ingredients: "Apples\nLess sugar",
        instructions: "Peel apples\nBake 48 min",
        changeSummary: "Reduced sugar",
        in: context
    )
    return NavigationStack {
        VersionDetailView(recipe: recipe, version: first)
    }
    .modelContainer(container)
}
