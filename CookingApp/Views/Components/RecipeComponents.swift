//
//  RecipeComponents.swift
//  CookingApp
//

import SwiftUI

// MARK: - Display helpers (computed from existing data; nothing is stored)

extension Recipe {
    /// The recipe's cooks, newest first.
    var cooksNewestFirst: [Cook] {
        cooks.sorted { $0.date > $1.date }
    }

    /// The photo from the most recent cook that has one, used as the recipe's picture.
    var latestPhotoFilename: String? {
        cooksNewestFirst.lazy.compactMap(\.photoFilename).first
    }

    /// A quiet provenance line, e.g. "Original recipe" or "Adapted from example.com".
    var attributionText: String? {
        if let source {
            return source.attributionText
        }
        // Fallback for any recipe that hasn't been given a source yet.
        return sourceURL.flatMap(RecipeSource.displayHost(for:)).map { "Adapted from \($0)" }
    }

    /// A web link for the source, if there's a valid one.
    var sourceLink: URL? {
        guard let string = displaySourceURL, let url = URL(string: string), url.scheme != nil else {
            return nil
        }
        return url
    }

    /// e.g. "Cooked 3 times", or `nil` if it hasn't been cooked.
    var cookedCountText: String? {
        switch cooks.count {
        case 0: nil
        case 1: "Cooked once"
        default: "Cooked \(cooks.count) times"
        }
    }

    /// e.g. "Version 2", or `nil` when there's only one version (most people never need to see it).
    var versionLabel: String? {
        guard versions.count > 1, let currentVersion else { return nil }
        return "Version \(currentVersion.versionNumber)"
    }
}

// MARK: - Thumbnail

/// A recipe's picture: its latest cook photo, or a calm placeholder.
struct RecipeThumbnail: View {
    let recipe: Recipe
    var cornerRadius: CGFloat = 12

    var body: some View {
        if let filename = recipe.latestPhotoFilename {
            CookPhotoView(filename: filename, aspectRatio: 1, cornerRadius: cornerRadius)
        } else {
            PhotoPlaceholder(cornerRadius: cornerRadius)
        }
    }
}

/// A neutral square used when there's no photo. Doesn't nag the user to add one.
struct PhotoPlaceholder: View {
    var cornerRadius: CGFloat = 12

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius)
            .fill(.fill.tertiary)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                Image(systemName: "fork.knife")
                    .font(.title3)
                    .foregroundStyle(.tertiary)
            }
            .accessibilityHidden(true)
    }
}

// MARK: - Provenance

/// The recipe's provenance in a quiet style, always left-aligned:
/// "Adapted from Sally's Baking Addiction", then "Original recipe ↗" when
/// there's a web link.
struct SourceAttributionView: View {
    let recipe: Recipe
    /// Whether to show the link to the original (off inside list rows).
    var isLinked = true

    var body: some View {
        if let text = recipe.attributionText {
            VStack(alignment: .leading, spacing: 4) {
                Text(text)
                if isLinked, let link = recipe.sourceLink {
                    // Kept separate from the attribution text: a long, wrapping
                    // link label would otherwise be centered like a button.
                    Link(destination: link) {
                        HStack(spacing: 4) {
                            Text("Original recipe")
                            Image(systemName: "arrow.up.right")
                                .imageScale(.small)
                        }
                    }
                    .accessibilityHint("Opens the source in your browser")
                }
            }
            .font(.appSubheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
        }
    }
}

// MARK: - Recipe text, formatted for cooking

/// Ingredients and instructions laid out for someone actively cooking:
/// one ingredient per line, and numbered, well-spaced steps.
struct RecipeTextView: View {
    let ingredients: String
    let instructions: String

    var body: some View {
        VStack(alignment: .leading, spacing: 32) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeading("Ingredients")
                let lines = Self.ingredientLines(from: ingredients)
                if lines.isEmpty {
                    EmptyLine("No ingredients added.")
                } else {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        IngredientLine(text: line)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                SectionHeading("Instructions")
                let items = Self.stepItems(from: instructions)
                let stepCount = items.filter { $0.number != nil }.count
                if items.isEmpty {
                    EmptyLine("No instructions added.")
                } else if items.count == 1, stepCount == 1 {
                    // A single paragraph reads better without a lone "1".
                    Text(items[0].text)
                        .lineSpacing(4)
                } else {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                            if let number = item.number {
                                StepRow(number: number, text: item.text)
                            } else {
                                // A section heading like "For the filling:" — not a numbered step.
                                Text(item.text)
                                    .font(.appLabel)
                                    .foregroundStyle(.secondary)
                                    .accessibilityAddTraits(.isHeader)
                            }
                        }
                    }
                }
            }
        }
        .font(.appBody)  // ingredients and steps; headings override this
        .textSelection(.enabled)
    }

    /// Non-empty lines, with any leading "-", "•", or "*" bullet removed.
    static func ingredientLines(from text: String) -> [String] {
        text.split(whereSeparator: \.isNewline)
            .map { line in
                var line = line.trimmingCharacters(in: .whitespaces)
                if let first = line.first, "-•*".contains(first) {
                    line = String(line.dropFirst()).trimmingCharacters(in: .whitespaces)
                }
                return line
            }
            .filter { !$0.isEmpty }
    }

    /// Steps numbered in order, with section and phase headings ("For the filling:")
    /// left unnumbered. Uses the same rules as the stored step sections, so a
    /// step like "For the sauce: Whisk…" shows as a "For the sauce:" heading
    /// above "Whisk…" when the recipe consistently labels its steps.
    static func stepItems(from text: String) -> [(number: Int?, text: String)] {
        var number = 0
        var items: [(number: Int?, text: String)] = []
        for section in RecipeTextStructurer.stepSections(from: text) {
            if let title = section.title {
                items.append((nil, "\(title):"))
            }
            for step in section.steps {
                number += 1
                items.append((number, step.text))
            }
        }
        return items
    }
}

/// Recipe-level notes (tips, storage, substitutions), shown after the instructions.
/// Shows nothing when there are no notes.
struct RecipeNotesView: View {
    let notes: String?

    var body: some View {
        if let notes = ImportDraft.clean(notes) {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeading("Notes")
                Text(notes)
                    .font(.appBody)
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A section title like "Ingredients".
struct SectionHeading: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(.appHeading)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct IngredientLine: View {
    let text: String

    /// Lines like "For the sauce:" act as small subheadings.
    private var isSubheading: Bool {
        text.hasSuffix(":")
    }

    var body: some View {
        if isSubheading {
            Text(text)
                .font(.appLabel)
                .foregroundStyle(.secondary)
                .padding(.top, 6)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("•")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text(text)
            }
        }
    }
}

private struct StepRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.appBodyEmphasis)
                .monospacedDigit()
                .foregroundStyle(.tint)
                .frame(minWidth: 20, alignment: .leading)
                .accessibilityLabel("Step \(number)")
            Text(text)
                .lineSpacing(4)
        }
    }
}

private struct EmptyLine: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .foregroundStyle(.secondary)
    }
}
