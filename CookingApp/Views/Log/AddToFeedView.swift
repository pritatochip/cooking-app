//
//  AddToFeedView.swift
//  CookingApp
//

import SwiftUI
import SwiftData
import PhotosUI

/// Posting a cooking memory, in short steps:
///
/// 1. **Photo** — the star of the post (optional).
/// 2. **What is it?** — a dish, or a saved recipe. Skipped from "I Made This".
/// 3. **Rating and note** — both optional; date and Made/Ate live under More Details.
///
/// - `AddToFeedView()` is the general "+" from the Cooking Feed.
/// - `AddToFeedView(recipe:)` is "I Made This" from a recipe: it already knows the
///   recipe and the exact version being cooked, and records the entry as made.
struct AddToFeedView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: CookPostDraft
    @State private var path: [Step] = []

    private enum Step: Hashable {
        case what
        case details
    }

    init() {
        _draft = State(initialValue: CookPostDraft(recipe: nil))
    }

    init(recipe: Recipe) {
        _draft = State(initialValue: CookPostDraft(recipe: recipe))
    }

    var body: some View {
        NavigationStack(path: $path) {
            PhotoStepView(draft: draft) {
                path.append(draft.isRecipeLog ? .details : .what)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(for: Step.self) { step in
                switch step {
                case .what:
                    WhatStepView(draft: draft) {
                        path.append(.details)
                    }
                case .details:
                    DetailsStepView(draft: draft) {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Draft

/// Everything being posted, shared by the steps. Nothing is saved until Post.
@MainActor
@Observable
final class CookPostDraft {
    /// Set when logging from a recipe's "I Made This".
    let fixedRecipe: Recipe?
    /// The exact version being cooked, captured when the flow opened.
    let fixedVersion: RecipeVersion?

    var dishName = ""
    /// A saved recipe chosen in "What is it?".
    var selectedRecipe: Recipe?

    var photoJPEGData: Data?
    var photoPreview: UIImage?
    var isLoadingPhoto = false

    /// `nil` means not rated. Nothing is pre-selected.
    var rating: Double?
    var note = ""
    /// Defaults to right now, including the time.
    var date = Date.now
    /// Made / Ate, or `nil` if the user doesn't say.
    var kind: CookKind?

    init(recipe: Recipe?) {
        fixedRecipe = recipe
        fixedVersion = recipe?.currentVersion
    }

    var isRecipeLog: Bool { fixedRecipe != nil }

    /// The recipe this post is linked to, if any.
    var recipe: Recipe? { fixedRecipe ?? selectedRecipe }

    var displayName: String {
        recipe?.title ?? Dish.cleanedName(dishName)
    }

    var canContinueFromWhat: Bool {
        recipe != nil || !Dish.cleanedName(dishName).isEmpty
    }

    /// "Version 3" when the recipe has more than one version.
    var versionText: String? {
        guard let recipe, recipe.versions.count > 1,
              let version = fixedRecipe != nil ? fixedVersion : recipe.currentVersion else { return nil }
        return "Version \(version.versionNumber)"
    }

    /// Loads a picked photo and prepares a resized JPEG in the background.
    func loadPhoto(from item: PhotosPickerItem) async {
        isLoadingPhoto = true
        defer { isLoadingPhoto = false }
        guard let original = try? await item.loadTransferable(type: Data.self) else { return }
        let jpeg = await Task.detached { PhotoStorage.makeResizedJPEG(from: original) }.value
        guard let jpeg else { return }
        photoJPEGData = jpeg
        photoPreview = UIImage(data: jpeg)
    }

    func removePhoto() {
        photoJPEGData = nil
        photoPreview = nil
    }

    /// Saves the cook. The same rules as before: a recipe post uses the recipe's
    /// dish and version; a casual post reuses a matching dish or creates one.
    func post(in context: ModelContext) {
        let dish: Dish?
        if let recipe {
            recipe.createDishIfNeeded(in: context)
            dish = recipe.dish
        } else {
            dish = Dish.findOrCreate(named: dishName, in: context)
        }

        // If writing the photo fails, the cook is still saved without it.
        let photoFilename = photoJPEGData.flatMap { try? PhotoStorage.save(jpegData: $0) }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        let cook = Cook(
            recipe: recipe,
            // "I Made This" keeps the exact version that was open; a recipe picked
            // here uses its current version.
            recipeVersion: fixedRecipe != nil ? fixedVersion : selectedRecipe?.currentVersion,
            date: date,
            rating: rating,
            note: trimmedNote.isEmpty ? nil : trimmedNote,
            photoFilename: photoFilename,
            // "I Made This" is, by definition, made.
            kind: isRecipeLog ? .made : kind
        )
        context.insert(cook)
        cook.dish = dish
        try? context.save()
    }
}

// MARK: - Step 1: Photo

private struct PhotoStepView: View {
    let draft: CookPostDraft
    var onContinue: () -> Void

    @State private var pickerItem: PhotosPickerItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StepHeading(
                    title: "Add to Cooking Feed",
                    subtitle: draft.fixedRecipe.map { recipe in
                        [recipe.title, draft.versionText].compactMap { $0 }.joined(separator: " · ")
                    }
                )

                // The photo is the center of the post.
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    photoArea
                }
                .buttonStyle(.plain)
                .disabled(draft.isLoadingPhoto)
                .accessibilityLabel(draft.photoPreview == nil ? "Choose Photo" : "Change Photo")

                VStack(spacing: 12) {
                    if draft.photoPreview != nil {
                        PrimaryButton(title: "Continue", action: onContinue)
                        HStack(spacing: 24) {
                            PhotosPicker("Change Photo", selection: $pickerItem, matching: .images)
                            Button("Remove", role: .destructive) {
                                withAnimation { draft.removePhoto() }
                            }
                        }
                        .font(.appSubheadline)
                    } else {
                        PhotosPicker(selection: $pickerItem, matching: .images) {
                            Text("Choose Photo")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)

                        Button("Continue without photo", action: onContinue)
                            .font(.appSubheadline)
                            .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .appScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItem) {
            guard let item = pickerItem else { return }
            Task {
                await draft.loadPhoto(from: item)
                pickerItem = nil
            }
        }
    }

    @ViewBuilder
    private var photoArea: some View {
        if let preview = draft.photoPreview {
            CookPhotoImage(image: preview, aspectRatio: 4 / 5, cornerRadius: 24)
        } else {
            RoundedRectangle(cornerRadius: 24)
                .fill(.fill.tertiary)
                .aspectRatio(4 / 5, contentMode: .fit)
                .overlay {
                    if draft.isLoadingPhoto {
                        ProgressView()
                            .controlSize(.large)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.badge.plus")
                                .font(.system(.largeTitle))
                                .foregroundStyle(.tint)
                            Text("Add a photo")
                                .font(.appHeading)
                            Text("Optional — but it's the best part.")
                                .font(.appSubheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding()
                    }
                }
        }
    }
}

// MARK: - Step 2: What is it?

private struct WhatStepView: View {
    @Bindable var draft: CookPostDraft
    var onContinue: () -> Void

    @Query(sort: \Dish.createdAt, order: .reverse) private var dishes: [Dish]
    @FocusState private var isNameFocused: Bool

    /// Existing dishes to pick from: the most recent ones, or ones matching what's typed.
    private var suggestions: [Dish] {
        let typed = Dish.matchKey(for: draft.dishName)
        let matches = typed.isEmpty
            ? dishes
            : dishes.filter {
                let key = Dish.matchKey(for: $0.name)
                return key.contains(typed) && key != typed
            }
        return Array(matches.prefix(5))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                StepHeading(title: "What is it?", subtitle: nil)

                if let recipe = draft.selectedRecipe {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Saved recipe", systemImage: "book.closed")
                            .font(.appSubheadline)
                            .foregroundStyle(.secondary)
                        Text(recipe.title)
                            .font(.appTitle3)
                        Button("Don't use a recipe") {
                            draft.selectedRecipe = nil
                        }
                        .font(.appSubheadline)
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .softFieldBackground()
                } else {
                    TextField("Dish", text: $draft.dishName, prompt: Text("e.g. Ground Beef & Rice"))
                        .font(.appTitle3)
                        .submitLabel(.next)
                        .focused($isNameFocused)
                        .onSubmit {
                            if draft.canContinueFromWhat { onContinue() }
                        }
                        .softFieldBackground()

                    if !suggestions.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(draft.dishName.isEmpty ? "Recent" : "Suggestions")
                                .font(.appSubheadline)
                                .foregroundStyle(.secondary)
                            ForEach(suggestions) { dish in
                                Button {
                                    draft.dishName = dish.name
                                } label: {
                                    Label(dish.name, systemImage: "arrow.uturn.backward")
                                        .font(.appBody)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.vertical, 8)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    NavigationLink {
                        RecipePickerView(selection: $draft.selectedRecipe)
                    } label: {
                        Label("Use a saved recipe", systemImage: "book.closed")
                            .font(.appBody)
                    }
                    .padding(.top, 4)
                }

                PrimaryButton(title: "Continue", action: onContinue)
                    .disabled(!draft.canContinueFromWhat)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .appScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if draft.selectedRecipe == nil { isNameFocused = true }
        }
    }
}

// MARK: - Step 3: Rating and note

private struct DetailsStepView: View {
    @Bindable var draft: CookPostDraft
    var onPosted: () -> Void

    @Environment(\.modelContext) private var modelContext
    @State private var isShowingMoreDetails = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // What's being posted.
                HStack(spacing: 14) {
                    if let preview = draft.photoPreview {
                        CookPhotoImage(image: preview, aspectRatio: 1, cornerRadius: 12)
                            .frame(width: 64, height: 64)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(draft.displayName)
                            .font(.appTitle3)
                        if let versionText = draft.versionText {
                            Text(versionText)
                                .font(.appSubheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading("How was it?")
                    RatingPicker(rating: $draft.rating)
                }

                VStack(alignment: .leading, spacing: 10) {
                    SectionHeading("Note")
                    TextField("Note", text: $draft.note, prompt: Text("Add a note (optional)"), axis: .vertical)
                        .font(.appBody)
                        .lineLimit(3...8)
                        .softFieldBackground()
                }

                DisclosureGroup("More Details", isExpanded: $isShowingMoreDetails) {
                    VStack(alignment: .leading, spacing: 16) {
                        // From "I Made This", it's always made — no need to ask.
                        if !draft.isRecipeLog {
                            Picker("Made or ate", selection: $draft.kind) {
                                Text("Not set").tag(CookKind?.none)
                                ForEach(CookKind.allCases, id: \.self) { kind in
                                    Text(kind.label).tag(CookKind?.some(kind))
                                }
                            }
                            .pickerStyle(.segmented)
                        }
                        DatePicker("When", selection: $draft.date, displayedComponents: [.date, .hourAndMinute])
                            .font(.appBody)
                    }
                    .padding(.top, 12)
                }
                .font(.appHeading)
                .tint(.primary)

                PrimaryButton(title: "Post", action: post)
                    .disabled(draft.isLoadingPhoto)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .appScreenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Post", action: post)
                    .disabled(draft.isLoadingPhoto)
            }
        }
    }

    private func post() {
        draft.post(in: modelContext)
        onPosted()
    }
}

// MARK: - Shared pieces

/// A large step title with an optional line underneath.
private struct StepHeading: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.appLargeTitle)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.appSubheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.top, 8)
    }
}

/// The main full-width button for a step.
private struct PrimaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}

/// A simple list for choosing one of the user's saved recipes.
private struct RecipePickerView: View {
    @Binding var selection: Recipe?

    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if recipes.isEmpty {
                ContentUnavailableView(
                    "No recipes yet",
                    systemImage: "book.closed",
                    description: Text("Save recipes in the Recipes tab to use them here.")
                )
            } else {
                List(recipes) { recipe in
                    Button {
                        selection = recipe
                        dismiss()
                    } label: {
                        Text(recipe.title)
                            .font(.appBody)
                            .foregroundStyle(.primary)
                    }
                    .listRowBackground(Color.clear)
                }
                .listStyle(.plain)
            }
        }
        .appScreenBackground()
        .navigationTitle("Choose a Recipe")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension View {
    /// A soft rounded background for fields and small cards in the posting flow.
    func softFieldBackground() -> some View {
        self
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 14))
    }
}

#Preview("Cooking Feed +") {
    AddToFeedView()
        .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}

#Preview("I Made This") {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self, Dish.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(title: "Apple Cider Cookies")
    container.mainContext.insert(recipe)
    recipe.createFirstVersionIfNeeded(in: container.mainContext)
    return AddToFeedView(recipe: recipe)
        .modelContainer(container)
}
