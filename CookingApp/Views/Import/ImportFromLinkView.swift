//
//  ImportFromLinkView.swift
//  CookingApp
//

import SwiftUI

/// Paste a link → Import Recipe → (on success) Review Recipe.
struct ImportFromLinkView: View {
    /// Called with the draft when an import succeeds (or when the user chooses
    /// to enter the recipe themselves after a failed import).
    var onImported: (ImportDraft) -> Void

    @State private var linkText = ""
    @State private var isImporting = false
    @State private var importError: RecipeImportError?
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
                        importError = nil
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
                    VStack(alignment: .leading, spacing: 6) {
                        Label(importError.errorDescription ?? "Import failed", systemImage: "exclamationmark.triangle")
                            .font(.headline)
                        if let suggestion = importError.recoverySuggestion {
                            Text(suggestion)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)

                    if importError == .noRecipeFound, let url = RecipeLinkImporter.normalizedURL(from: linkText) {
                        Button("Enter It Myself") {
                            onImported(manualDraft(for: url))
                        }
                    }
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

    private func startImport() {
        guard canImport else { return }
        isLinkFocused = false
        importError = nil
        isImporting = true
        let link = linkText

        importTask = Task {
            defer { isImporting = false }
            do {
                let draft = try await RecipeLinkImporter.importRecipe(from: link)
                guard !Task.isCancelled else { return }
                onImported(draft)
            } catch let error as RecipeImportError {
                importError = error
            } catch {
                importError = .unreachable
            }
        }
    }

    /// A blank recipe that keeps the link as its source, for when the page couldn't be read.
    /// Only the link is recorded — no other source details are guessed.
    private func manualDraft(for url: URL) -> ImportDraft {
        var draft = ImportDraft.manual
        draft.sourceType = .website
        draft.originalURL = url.absoluteString
        draft.warnings = ["We couldn't read this page automatically, so enter the recipe below. The link is saved as its source."]
        return draft
    }
}

#Preview {
    NavigationStack {
        ImportFromLinkView { _ in }
    }
}
