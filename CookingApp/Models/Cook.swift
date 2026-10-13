//
//  Cook.swift
//  CookingApp
//

import Foundation
import SwiftData

/// A single time the user made some food.
///
/// A cook can follow a saved recipe (with `recipe` and `recipeVersion` set),
/// or be a casual log of a dish with no recipe at all.
@Model
final class Cook {
    var id: UUID

    /// What was made. Optional only so older saved cooks can load safely;
    /// every cook created now gets a dish, and older ones are filled in at launch.
    var dish: Dish?

    /// The saved recipe that was followed, if any. `nil` for casual logs.
    var recipe: Recipe?

    /// The exact version of the recipe that was followed for this cook.
    /// `nil` for casual logs.
    var recipeVersion: RecipeVersion?

    var date: Date

    /// A score from 1 to 10, or `nil` if the user didn't rate it.
    var rating: Double?

    /// The one piece of free text the user writes about this cook,
    /// e.g. "Less sugar and baked two minutes shorter. Best batch yet."
    var note: String?

    /// The filename of this cook's photo inside the app's local photo folder.
    /// Only the name is stored here — the image itself lives on disk (see `PhotoStorage`).
    var photoFilename: String?

    // MARK: Legacy fields
    // Earlier versions of the app asked for several kinds of text. Their contents
    // were copied into `note` at launch (see `migrateLegacyTextIfNeeded`). They're
    // kept, unchanged, as a safety net, but are no longer shown or written to.

    var caption: String?
    var notes: String
    var adjustments: String?
    var wouldMakeAgain: Bool

    /// Whether the legacy text above has already been copied into `note`.
    /// Prevents the copy from happening twice.
    var legacyTextMigrated: Bool = false

    init(
        id: UUID = UUID(),
        recipe: Recipe? = nil,
        recipeVersion: RecipeVersion? = nil,
        date: Date = .now,
        rating: Double? = nil,
        note: String? = nil,
        photoFilename: String? = nil
    ) {
        self.id = id
        self.recipe = recipe
        self.recipeVersion = recipeVersion
        self.date = date
        self.rating = rating
        self.note = note
        self.photoFilename = photoFilename
        // New cooks never have legacy text.
        self.caption = nil
        self.notes = ""
        self.adjustments = nil
        self.wouldMakeAgain = false
        self.legacyTextMigrated = true
    }
}

extension Cook {
    /// The name to show for this cook.
    ///
    /// - Linked to a recipe: the recipe's *current* title, read live, so renaming a
    ///   recipe updates every cook of it. (The recipe's Dish name was copied from the
    ///   title when the recipe was created and doesn't follow renames, so it isn't
    ///   used here.)
    /// - Otherwise (a casual log): the dish name.
    var displayName: String {
        recipe?.title ?? dish?.name ?? "Untitled"
    }

    /// e.g. "8/10" or "9.5/10", or `nil` if unrated.
    var ratingText: String? {
        rating.map { "\($0.formatted(.number.precision(.fractionLength(0...1))))/10" }
    }

    /// Whether this cook followed a saved recipe version that can be built on.
    var canUpdateRecipe: Bool {
        recipe != nil && recipeVersion != nil
    }

    /// Copies any old caption / notes / adjustments text into `note`, once.
    ///
    /// - Each non-empty field becomes its own line, in the order:
    ///   caption, notes, then adjustments (prefixed "Changes: " so its meaning isn't lost).
    /// - Identical text in two fields is only included once.
    /// - The legacy fields themselves are left untouched.
    ///
    /// Returns `true` if the cook was changed.
    @discardableResult
    func migrateLegacyTextIfNeeded() -> Bool {
        guard !legacyTextMigrated else { return false }

        var lines: [String] = []
        func add(_ text: String?, prefix: String = "") {
            guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !text.isEmpty,
                  !lines.contains(text),
                  !lines.contains(prefix + text) else { return }
            lines.append(prefix + text)
        }
        add(caption)
        add(notes)
        add(adjustments, prefix: "Changes: ")

        if !lines.isEmpty {
            let legacyText = lines.joined(separator: "\n")
            if let note, !note.isEmpty {
                self.note = note + "\n" + legacyText
            } else {
                note = legacyText
            }
        }
        legacyTextMigrated = true
        return true
    }
}
