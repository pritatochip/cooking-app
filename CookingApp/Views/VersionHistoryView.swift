//
//  VersionHistoryView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Every version of a recipe, newest first, for embedding in a scrolling page
/// (the recipe's Versions tab). Tapping a version opens it.
struct VersionHistoryList: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(recipe.versionsNewestFirst) { version in
                NavigationLink {
                    VersionDetailView(recipe: recipe, version: version)
                } label: {
                    HStack {
                        VersionRow(version: version, isCurrent: version == recipe.currentVersion)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 14)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider()
            }

            Text("When you change a recipe's ingredients or instructions, the earlier version is kept here, along with the cooks that used it.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.top, 14)
        }
    }
}

/// One version in the history.
struct VersionRow: View {
    let version: RecipeVersion
    let isCurrent: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text("Version \(version.versionNumber)")
                    .font(.headline)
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
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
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
        case 1: "Cooked once"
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
        ScrollView {
            VersionHistoryList(recipe: recipe)
                .padding()
        }
    }
    .modelContainer(container)
}
