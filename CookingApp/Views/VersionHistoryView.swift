//
//  VersionHistoryView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Lists every version of a recipe, newest first.
struct VersionHistoryView: View {
    let recipe: Recipe

    var body: some View {
        List(recipe.versionsNewestFirst) { version in
            NavigationLink {
                VersionDetailView(recipe: recipe, version: version)
            } label: {
                VersionRow(version: version, isCurrent: version == recipe.currentVersion)
            }
        }
        .navigationTitle("Version History")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One row in the version history list.
private struct VersionRow: View {
    let version: RecipeVersion
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Version \(version.versionNumber)")
                    .font(.headline)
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
        .padding(.vertical, 2)
    }
}

/// A small "Current" pill marking the active version.
struct CurrentBadge: View {
    var body: some View {
        Text("Current")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(.tint.opacity(0.15), in: Capsule())
            .foregroundStyle(.tint)
    }
}

/// The version's change summary in quotes, or "Original" for a first version.
struct VersionSummaryText: View {
    let version: RecipeVersion

    var body: some View {
        if let summary = version.changeSummary {
            Text("“\(summary)”")
                .italic()
        } else if version.parentVersion == nil {
            Text("Original")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}

extension RecipeVersion {
    /// e.g. "Cooked 3 times" or "Not cooked yet"
    var cookedText: String {
        switch cooks.count {
        case 0: "Not cooked yet"
        case 1: "Cooked 1 time"
        default: "Cooked \(cooks.count) times"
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
    recipe.createNewVersion(
        ingredients: "Apples\nLess sugar",
        instructions: "Bake 48 min",
        changeSummary: "Reduced sugar and baked two minutes less",
        in: context
    )
    return NavigationStack {
        VersionHistoryView(recipe: recipe)
    }
    .modelContainer(container)
}
