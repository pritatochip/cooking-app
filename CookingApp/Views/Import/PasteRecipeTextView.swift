//
//  PasteRecipeTextView.swift
//  CookingApp
//

import SwiftUI

/// Paste recipe text from anywhere → Create Recipe Draft → Review Recipe.
/// Uses the same text parser as photo and screenshot imports.
struct PasteRecipeTextView: View {
    /// Called with the draft built from the pasted text.
    var onImported: (ImportDraft) -> Void

    @State private var text = ""
    @FocusState private var isEditorFocused: Bool

    private var hasText: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Form {
            Section {
                TextEditor(text: $text)
                    .font(.appBody)
                    .frame(minHeight: 320)
                    .focused($isEditorFocused)
                    .overlay(alignment: .topLeading) {
                        if text.isEmpty {
                            Text("Paste a recipe here — from a caption, a message, a note, or a website.")
                                .font(.appBody)
                                .foregroundStyle(.tertiary)
                                .padding(.top, 8)
                                .padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }

                PasteButton(payloadType: String.self) { strings in
                    if let pasted = strings.first {
                        text = text.isEmpty ? pasted : text + "\n" + pasted
                    }
                }
            } footer: {
                Text("We'll find the title, ingredients, and steps for you to review.")
            }

            Section {
                Button {
                    isEditorFocused = false
                    onImported(ImportDraft.fromText(text, method: .pastedText))
                } label: {
                    Text("Create Recipe Draft")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .disabled(!hasText)
            }
        }
        .navigationTitle("Paste Recipe Text")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            isEditorFocused = true
        }
    }
}

#Preview {
    NavigationStack {
        PasteRecipeTextView { _ in }
    }
}
