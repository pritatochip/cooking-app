//
//  Typography.swift
//  CookingApp
//

import SwiftUI

/// The app's content typefaces: Avenir Next (built into iOS, nothing bundled).
///
/// Each style is tied to a system text style with `relativeTo:`, so it scales
/// with Dynamic Type just like the system font. Standard system UI (navigation
/// bars, tab bar, buttons, forms, alerts, menus) keeps the native system font.
extension Font {
    private enum AvenirNext {
        static let regular = "AvenirNext-Regular"
        static let medium = "AvenirNext-Medium"
        static let demiBold = "AvenirNext-DemiBold"
    }

    // MARK: Titles & headings (Demi Bold)

    /// The main title on a recipe page.
    static let appLargeTitle = custom(AvenirNext.demiBold, size: 34, relativeTo: .largeTitle)
    /// Secondary page titles, e.g. "Version 3".
    static let appTitle2 = custom(AvenirNext.demiBold, size: 22, relativeTo: .title2)
    /// Recipe and dish names in lists and feeds.
    static let appTitle3 = custom(AvenirNext.demiBold, size: 20, relativeTo: .title3)
    /// Section headings like "Ingredients", and other important labels.
    static let appHeading = custom(AvenirNext.demiBold, size: 17, relativeTo: .headline)
    /// Emphasized body-sized text, e.g. step numbers.
    static let appBodyEmphasis = custom(AvenirNext.demiBold, size: 17, relativeTo: .body)
    /// Ratings and small statistics.
    static let appRating = custom(AvenirNext.demiBold, size: 15, relativeTo: .subheadline)
    /// The big number above the rating slider, e.g. "8.7".
    static let appRatingDisplay = custom(AvenirNext.demiBold, size: 44, relativeTo: .largeTitle)

    // MARK: Content (Regular, Medium sparingly)

    /// Ingredients, instructions, notes, and other recipe content.
    static let appBody = custom(AvenirNext.regular, size: 17, relativeTo: .body)
    /// Source attribution, dates, cook counts, version details.
    static let appSubheadline = custom(AvenirNext.regular, size: 15, relativeTo: .subheadline)
    /// Small in-content labels, e.g. ingredient group names like "For the sauce:".
    static let appLabel = custom(AvenirNext.medium, size: 15, relativeTo: .subheadline)
    /// Small explanatory notes.
    static let appFootnote = custom(AvenirNext.regular, size: 13, relativeTo: .footnote)
    /// Tiny badges like "Current".
    static let appCaption = custom(AvenirNext.medium, size: 12, relativeTo: .caption)
}
