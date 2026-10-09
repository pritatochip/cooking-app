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
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Version \(version.versionNumber)")
                            .font(.title2)
                            .bold()
                        if isCurrent {
                            CurrentBadge()
                        }
                    }

                    Text(version.createdAt, format: .dateTime.month().day().year())
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    VersionSummaryText(version: version)

                    Text(version.cookedText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                if isCurrent {
                    Text("This is your current recipe.")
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
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }

            Section("Ingredients") {
                textOrPlaceholder(version.ingredients, placeholder: "No ingredients.")
            }

            Section("Instructions") {
                textOrPlaceholder(version.instructions, placeholder: "No instructions.")
            }
        }
        .navigationTitle("Version \(version.versionNumber)")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Shows the text, or a gray placeholder if the text is empty.
    @ViewBuilder
    private func textOrPlaceholder(_ text: String, placeholder: String) -> some View {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(placeholder)
                .foregroundStyle(.secondary)
        } else {
            Text(text)
        }
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = container.mainContext
    let recipe = Recipe(title: "Apple Pie", ingredients: "Apples\nSugar", instructions: "Bake 50 min")
    context.insert(recipe)
    recipe.createFirstVersionIfNeeded(in: context)
    let first = recipe.currentVersion!
    recipe.createNewVersion(
        ingredients: "Apples\nLess sugar",
        instructions: "Bake 48 min",
        changeSummary: "Reduced sugar",
        in: context
    )
    return NavigationStack {
        VersionDetailView(recipe: recipe, version: first)
    }
    .modelContainer(container)
}
