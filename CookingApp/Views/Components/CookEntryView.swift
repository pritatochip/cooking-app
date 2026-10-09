//
//  CookEntryView.swift
//  CookingApp
//

import SwiftUI

/// One cook, shown as a relaxed feed entry: photo, rating, note, and when.
///
/// Used both on Home (with the dish name) and in a recipe's History (without it,
/// since the recipe page already says what it is). Casual cooks look just as
/// complete as recipe cooks — recipe details only appear when they exist.
struct CookEntryView: View {
    let cook: Cook
    /// Show the dish name as the entry's title (Home), or leave it out (recipe History).
    var showsDishName = true

    /// Only mention the version when the recipe has more than one.
    private var versionText: String? {
        guard let version = cook.recipeVersion,
              let recipe = cook.recipe,
              recipe.versions.count > 1 else { return nil }
        return "Version \(version.versionNumber)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsDishName {
                Text(cook.displayName)
                    .font(.title3.weight(.semibold))
                    .fontDesign(.serif)
            }

            if let photoFilename = cook.photoFilename {
                CookPhotoView(filename: photoFilename, cornerRadius: 16)
            }

            if let rating = cook.rating {
                RatingLabel(rating: rating)
            }

            if let note = cook.note {
                Text(note)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                Text(cook.date.friendlyDayText)
                if let versionText {
                    Text("·")
                    Text(versionText)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A rating like "★ 9.2", quietly styled.
struct RatingLabel: View {
    let rating: Double

    var body: some View {
        Label {
            Text(rating, format: .number.precision(.fractionLength(0...1)))
                .fontWeight(.semibold)
                .monospacedDigit()
        } icon: {
            Image(systemName: "star.fill")
                .foregroundStyle(.orange)
        }
        .font(.subheadline)
        .accessibilityLabel("Rated \(rating.formatted(.number.precision(.fractionLength(0...1)))) out of 10")
    }
}

extension Date {
    /// "Today", "Yesterday", or a date like "Oct 9, 2026".
    var friendlyDayText: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return "Today" }
        if calendar.isDateInYesterday(self) { return "Yesterday" }
        return formatted(.dateTime.month().day().year())
    }
}
