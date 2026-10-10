//
//  AddRecipeView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// The starting point for adding a recipe: write your own, or bring one in.
/// Every option ends in the same Review Recipe screen before anything is saved.
struct AddRecipeView: View {
    /// Called with the new recipe after it's saved.
    var onSaved: (Recipe) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var path: [Route] = []

    private enum Route: Hashable {
        case importFromLink
        case importFromPhotos
        case pasteText
        case review(ImportDraft)
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    NavigationLink(value: Route.review(.manual)) {
                        AddOptionRow(
                            title: "Create My Own",
                            subtitle: "Write down a recipe of your own.",
                            systemImage: "square.and.pencil"
                        )
                    }
                    NavigationLink(value: Route.importFromLink) {
                        AddOptionRow(
                            title: "Import from Link",
                            subtitle: "Paste a link from a recipe website.",
                            systemImage: "link"
                        )
                    }
                    NavigationLink(value: Route.importFromPhotos) {
                        AddOptionRow(
                            title: "Import from Photo or Screenshot",
                            subtitle: "Cookbook pages, recipe cards, or screenshots — one or several.",
                            systemImage: "camera"
                        )
                    }
                    NavigationLink(value: Route.pasteText) {
                        AddOptionRow(
                            title: "Paste Recipe Text",
                            subtitle: "Paste a recipe copied from anywhere.",
                            systemImage: "doc.on.clipboard"
                        )
                    }
                }
            }
            .navigationTitle("Add Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .importFromLink:
                    ImportFromLinkView { draft in
                        path.append(.review(draft))
                    }
                case .importFromPhotos:
                    ImportFromPhotosView { draft in
                        path.append(.review(draft))
                    }
                case .pasteText:
                    PasteRecipeTextView { draft in
                        path.append(.review(draft))
                    }
                case .review(let draft):
                    ReviewRecipeView(draft: draft) { recipe in
                        onSaved(recipe)
                        dismiss()
                    }
                }
            }
        }
    }
}

/// One choice on the Add Recipe screen.
private struct AddOptionRow: View {
    let title: String
    let subtitle: String
    let systemImage: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: systemImage)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 32)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    AddRecipeView()
        .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}
