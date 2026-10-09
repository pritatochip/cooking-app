//
//  Cook.swift
//  CookingApp
//

import Foundation
import SwiftData

/// A single time the user cooked a recipe.
/// (Not used in the UI yet — this will be used in the next milestone.)
@Model
final class Cook {
    var id: UUID
    var recipe: Recipe?
    var date: Date
    var rating: Double
    var notes: String
    var wouldMakeAgain: Bool

    init(
        id: UUID = UUID(),
        recipe: Recipe? = nil,
        date: Date = .now,
        rating: Double = 0,
        notes: String = "",
        wouldMakeAgain: Bool = false
    ) {
        self.id = id
        self.recipe = recipe
        self.date = date
        self.rating = rating
        self.notes = notes
        self.wouldMakeAgain = wouldMakeAgain
    }
}
