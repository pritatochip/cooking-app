//
//  RecipeDetailsDraft.swift
//  CookingApp
//

import Foundation

/// Editable yield and time details, used by Review Recipe and Edit Recipe.
///
/// Times are whole minutes; `nil` means "not known". Nothing here is saved
/// until it's applied to a version.
nonisolated struct RecipeDetailsDraft: Hashable, Sendable {
    /// How the yield is described.
    enum YieldKind: String, CaseIterable, Hashable, Sendable {
        /// "Serves 4" — saved as an amount with the unit "servings".
        case serves
        /// "Makes 18 cookies" — saved as an amount and a unit.
        case makes
        /// Free text, e.g. "Makes one 9-inch pie" — saved as the original wording.
        case other

        var label: String {
            switch self {
            case .serves: "Serves"
            case .makes: "Makes"
            case .other: "Other"
            }
        }
    }

    var yieldKind: YieldKind = .serves
    /// The amount as typed, e.g. "4" or "4–6". Used for Serves and Makes.
    var yieldAmountText = ""
    /// What's made, e.g. "cookies" or "loaf". Used for Makes.
    var yieldUnit = ""
    /// Free-text yield. Used for Other.
    var yieldText = ""

    var prepTimeMinutes: Int?
    var cookTimeMinutes: Int?
    /// Extra time such as resting or chilling.
    var additionalTimeMinutes: Int?
    /// A total entered by the user or stated by the source.
    /// When `nil`, the total is calculated from the other times instead.
    var totalTimeMinutes: Int?

    /// The sum of the known times, or `nil` if none are known.
    var calculatedTotalMinutes: Int? {
        let parts = [prepTimeMinutes, cookTimeMinutes, additionalTimeMinutes].compactMap { $0 }
        return parts.isEmpty ? nil : parts.reduce(0, +)
    }

    /// The yield values these fields would save.
    var resolvedYield: (amount: Double?, upper: Double?, unit: String?, text: String?) {
        switch yieldKind {
        case .serves, .makes:
            guard let parsed = RecipeYield.parseAmount(yieldAmountText) else {
                return (nil, nil, nil, nil)
            }
            let unit = yieldKind == .serves ? "servings" : ImportDraft.clean(yieldUnit)
            return (parsed.amount, parsed.upper, unit, nil)
        case .other:
            return (nil, nil, nil, ImportDraft.clean(yieldText))
        }
    }

    /// How the yield will look on the recipe, using the same formatter as the
    /// recipe screens. `nil` when nothing usable has been entered.
    var yieldPreview: RecipeYield.Display? {
        let yield = resolvedYield
        return RecipeYield.display(amount: yield.amount, upper: yield.upper, unit: yield.unit, rawText: yield.text)
    }

    /// Whether the yield fields differ from another draft's.
    func yieldDiffers(from other: RecipeDetailsDraft) -> Bool {
        yieldKind != other.yieldKind
            || yieldAmountText != other.yieldAmountText
            || yieldUnit != other.yieldUnit
            || yieldText != other.yieldText
    }
}

extension RecipeVersion {
    /// This version's yield and times, ready for editing.
    ///
    /// Opens under the same wording the recipe displays (via `RecipeYield`):
    /// servings as Serves, items as Makes. Original wording that isn't a simple
    /// count opens as Other, so it can be edited without being reinterpreted.
    /// Opening the editor never changes what's stored — `apply` only writes
    /// fields the user actually edits.
    var detailsDraft: RecipeDetailsDraft {
        var draft = RecipeDetailsDraft(
            prepTimeMinutes: prepTimeMinutes,
            cookTimeMinutes: cookTimeMinutes,
            additionalTimeMinutes: additionalTimeMinutes,
            totalTimeMinutes: totalTimeMinutes
        )
        if let yieldAmount {
            draft.yieldAmountText = RecipeYield.amountText(amount: yieldAmount, upper: yieldAmountUpper)
            if RecipeYield.isServings(yieldUnit) {
                draft.yieldKind = .serves
            } else {
                draft.yieldKind = .makes
                draft.yieldUnit = yieldUnit ?? ""
            }
        } else if let yieldText, !yieldText.isEmpty {
            switch RecipeYield.interpret(yieldText) {
            case let .servings(amount, upper):
                draft.yieldKind = .serves
                draft.yieldAmountText = RecipeYield.amountText(amount: amount, upper: upper)
            case let .items(amount, upper, unit):
                draft.yieldKind = .makes
                draft.yieldAmountText = RecipeYield.amountText(amount: amount, upper: upper)
                draft.yieldUnit = unit
            case nil:
                draft.yieldKind = .other
                draft.yieldText = yieldText
            }
        }
        return draft
    }

    /// Saves edited details onto this version.
    ///
    /// Only fields the user actually changed are touched, so untouched values
    /// (and their original wording or parsed amounts) are kept exactly as they
    /// were. When a value *is* changed, its original wording (e.g. `prepTimeText`)
    /// no longer matches, so it is cleared. Returns `true` if anything changed.
    @discardableResult
    func apply(_ details: RecipeDetailsDraft) -> Bool {
        let current = detailsDraft
        var changed = false

        if details.yieldDiffers(from: current) {
            let yield = details.resolvedYield
            let newValues = (yield.amount, yield.upper, yield.unit, yield.text)
            // Switching kinds without entering anything new isn't a real change.
            if newValues != (yieldAmount, yieldAmountUpper, yieldUnit, yieldText) {
                yieldAmount = yield.amount
                yieldAmountUpper = yield.upper
                yieldUnit = yield.unit
                // Original wording is replaced by what the user entered (or
                // cleared, for Serves/Makes, since it described the old value).
                yieldText = yield.text
                changed = true
            }
        }
        if details.prepTimeMinutes != current.prepTimeMinutes {
            prepTimeMinutes = details.prepTimeMinutes
            prepTimeText = nil
            changed = true
        }
        if details.cookTimeMinutes != current.cookTimeMinutes {
            cookTimeMinutes = details.cookTimeMinutes
            cookTimeText = nil
            changed = true
        }
        if details.additionalTimeMinutes != current.additionalTimeMinutes {
            additionalTimeMinutes = details.additionalTimeMinutes
            additionalTimeText = nil
            changed = true
        }
        if details.totalTimeMinutes != current.totalTimeMinutes {
            totalTimeMinutes = details.totalTimeMinutes
            totalTimeText = nil
            changed = true
        }
        return changed
    }
}
