//
//  ImportFromLinkView.swift
//  CookingApp
//

import SwiftUI

/// Paste a link → Import Recipe → (on success) Review Recipe.
///
/// If the page holds several different recipes, the user picks one here.
/// If it holds none, the user can enter it themselves with the link kept.
struct ImportFromLinkView: View {
    /// Called with the draft when an import succeeds (or when the user chooses
    /// to enter the recipe themselves after no recipe was found).
    var onImported: (ImportDraft) -> Void

    @State private var linkText = ""
    @State private var isImporting = false
    @State private var importError: RecipeImportError?
    /// Several recipes found on the page, for the user to choose from.
    @State private var choices: [ImportDraft] = []
    /// The page's details when it had no recipe data.
    @State private var pageWithoutRecipe: ImportDraft?
    @State private var importTask: Task<Void, Never>?
    @FocusState private var isLinkFocused: Bool

    private var canImport: Bool {
        !isImporting && !linkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Form {
            Section {
                TextField("Recipe link", text: $linkText, prompt: Text("Paste a recipe link"))
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($isLinkFocused)
                    .onSubmit(startImport)
                    .onChange(of: linkText) {
                        clearResults()
                    }

                PasteButton(payloadType: String.self) { strings in
                    if let first = strings.first {
                        linkText = first.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
            } footer: {
                Text("Works with most recipe websites.")
            }

            if let importError {
                Section {
                    message(
                        importError.errorDescription ?? "Import failed",
                        detail: importError.recoverySuggestion
                    )
                }
            }

            if let pageWithoutRecipe {
                Section {
                    message(
                        "We couldn't find a recipe on that page",
                        detail: "Some sites don't share their recipes in a way we can read yet. You can still enter it yourself — we'll keep the link as the source."
                    )
                    Button("Enter It Myself") {
                        onImported(pageWithoutRecipe)
                    }
                }
            }

            if !choices.isEmpty {
                Section {
                    ForEach(Array(choices.enumerated()), id: \.offset) { _, draft in
                        Button {
                            onImported(draft)
                        } label: {
                            RecipeChoiceRow(draft: draft)
                        }
                    }
                } header: {
                    Text("This page has more than one recipe")
                } footer: {
                    Text("Choose the one you want to save.")
                }
            }

            Section {
                Button(action: startImport) {
                    HStack(spacing: 8) {
                        if isImporting {
                            ProgressView()
                        }
                        Text(isImporting ? "Importing…" : "Import Recipe")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .disabled(!canImport)
            }
        }
        .navigationTitle("Import from Link")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            isLinkFocused = true
        }
        .onDisappear {
            importTask?.cancel()
        }
    }

    private func message(_ title: String, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: "exclamationmark.triangle")
                .font(.headline)
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private func clearResults() {
        importError = nil
        choices = []
        pageWithoutRecipe = nil
    }

    private func startImport() {
        guard canImport else { return }
        isLinkFocused = false
        clearResults()
        isImporting = true
        let link = linkText

        importTask = Task {
            defer { isImporting = false }
            do {
                let result = try await RecipeLinkImporter.importRecipe(from: link)
                guard !Task.isCancelled else { return }
                switch result {
                case .recipe(let draft):
                    onImported(draft)
                case .choices(let drafts):
                    choices = drafts
                case .noRecipe(let draft):
                    pageWithoutRecipe = draft
                }
            } catch let error as RecipeImportError {
                importError = error
            } catch is CancellationError {
                // The screen was closed; nothing to show.
            } catch {
                importError = .unreachable
            }
        }
    }
}

/// One recipe to choose from, e.g. "Vanilla Frosting — 6 ingredients · 4 steps".
private struct RecipeChoiceRow: View {
    let draft: ImportDraft

    private var summary: String {
        func count(_ text: String) -> Int {
            RecipeTextStructurer.groups(from: text).reduce(0) { $0 + $1.lines.count }
        }
        let ingredients = count(draft.ingredients)
        let steps = count(draft.instructions)
        return [
            "\(ingredients) \(ingredients == 1 ? "ingredient" : "ingredients")",
            "\(steps) \(steps == 1 ? "step" : "steps")",
        ].joined(separator: " · ")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ImportDraft.clean(draft.title) ?? "Untitled recipe")
                .font(.body)
                .foregroundStyle(.primary)
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

#Preview {
    NavigationStack {
        ImportFromLinkView { _ in }
    }
}
