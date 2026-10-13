//
//  CookEntryView.swift
//  CookingApp
//

import SwiftUI

/// One cook, shown as a post: a header (name and when), the photo, then the
/// rating and note.
///
/// Used in the Cooking Feed (`.feed`: with the name and a large photo) and in a
/// recipe's History (`.history`: no name, since the recipe page already says
/// what it is). Casual cooks look just as complete as recipe cooks — recipe
/// details only appear when they exist.
struct CookEntryView: View {
    enum Style {
        /// Cooking Feed: name, large edge-to-edge-ish photo, generous spacing.
        case feed
        /// A recipe's History: no name, standard-width photo.
        case history
    }

    let cook: Cook
    var style: Style = .feed

    /// Side padding for text in the feed (the photo uses less, so it's nearly full width).
    private var textInset: CGFloat { style == .feed ? 20 : 0 }
    private var photoInset: CGFloat { style == .feed ? 10 : 0 }

    /// Only mention the version when the recipe has more than one.
    private var versionText: String? {
        guard let version = cook.recipeVersion,
              let recipe = cook.recipe,
              recipe.versions.count > 1 else { return nil }
        return "Version \(version.versionNumber)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header: what and when.
            VStack(alignment: .leading, spacing: 2) {
                if style == .feed {
                    Text(cook.displayName)
                        .font(.appTitle3)
                }
                HStack(spacing: 6) {
                    Text(cook.date.feedTimestamp)
                    if let versionText {
                        Text("·")
                        Text(versionText)
                    }
                }
                .font(.appSubheadline)
                .foregroundStyle(.secondary)
            }
            .padding(.horizontal, textInset)

            if let photoFilename = cook.photoFilename {
                CookPhotoView(
                    filename: photoFilename,
                    // A tall 4:5 frame makes food the focus of a feed post.
                    aspectRatio: style == .feed ? 4 / 5 : 4 / 3,
                    cornerRadius: style == .feed ? 20 : 16
                )
                .padding(.horizontal, photoInset)
            }

            if cook.rating != nil || cook.note != nil {
                VStack(alignment: .leading, spacing: 8) {
                    if let rating = cook.rating {
                        RatingLabel(rating: rating)
                    }
                    if let note = cook.note {
                        Text(note)
                            .font(.appBody)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, textInset)
            }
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
            Text(rating.ratingFormatted)
                .monospacedDigit()
        } icon: {
            Image(systemName: "star.fill")
                .foregroundStyle(.orange)
        }
        .font(.appRating)
        .accessibilityLabel("Rated \(rating.ratingFormatted) out of 10")
    }
}

extension Double {
    /// A rating with exactly one decimal place: 9 → "9.0", 8.64 → "8.6".
    var ratingFormatted: String {
        formatted(.number.precision(.fractionLength(1)))
    }
}

extension Date {
    /// Whether this date has a real time of day. Dates saved as exactly midnight
    /// are treated as "date only", so no misleading "12:00 AM" is shown.
    var hasTimeOfDay: Bool {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: self)
        return parts.hour != 0 || parts.minute != 0 || parts.second != 0
    }

    /// For feeds and lists: "Today · 7:42 PM", "Yesterday · 6:15 PM",
    /// "Oct 8 · 8:03 PM", or "Oct 8, 2025 · 8:03 PM" for earlier years.
    /// Date-only values show just the day, e.g. "Oct 8".
    var feedTimestamp: String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(self) {
            day = "Today"
        } else if calendar.isDateInYesterday(self) {
            day = "Yesterday"
        } else if calendar.isDate(self, equalTo: .now, toGranularity: .year) {
            day = formatted(.dateTime.month(.abbreviated).day())
        } else {
            day = formatted(.dateTime.month(.abbreviated).day().year())
        }
        guard hasTimeOfDay else { return day }
        return "\(day) · \(formatted(date: .omitted, time: .shortened))"
    }
}
