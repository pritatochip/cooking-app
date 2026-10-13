//
//  RatingPicker.swift
//  CookingApp
//

import SwiftUI

/// An optional 0.0–10.0 rating, chosen with a slider in steps of 0.1.
///
/// It starts as "Not rated" — nothing is assigned until the user touches the
/// slider. Once rated, a quiet Clear returns it to "Not rated". A light haptic
/// tick plays each time the rating crosses a whole number (7.0, 8.0, …).
struct RatingPicker: View {
    /// The rating, or `nil` for "Not rated".
    @Binding var rating: Double?

    static let range: ClosedRange<Double> = 0...10

    /// The whole number the rating is in (e.g. 8 for 8.4). Used to time the haptic
    /// ticks so they happen only on whole-number crossings, not every 0.1.
    private var wholeNumber: Int? {
        rating.map { Int($0.rounded(.down)) }
    }

    /// The slider's position. Unrated sits at the start, but reading it never
    /// creates a rating — only the user moving the slider does.
    private var sliderValue: Binding<Double> {
        Binding(
            get: { rating ?? Self.range.lowerBound },
            set: { newValue in
                // Exactly one decimal place, kept within 0.0–10.0.
                let tenths = (newValue * 10).rounded() / 10
                let clamped = min(max(tenths, Self.range.lowerBound), Self.range.upperBound)
                if rating != clamped {
                    rating = clamped
                }
            }
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                if let rating {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(rating.ratingFormatted)
                            .font(.appRatingDisplay)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: rating))
                        Text("/ 10")
                            .font(.appSubheadline)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityHidden(true)  // the slider itself announces the value
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Not rated")
                            .font(.appTitle3)
                            .foregroundStyle(.secondary)
                        Text("Slide to rate")
                            .font(.appFootnote)
                            .foregroundStyle(.tertiary)
                    }
                    .accessibilityHidden(true)
                }

                Spacer()

                if rating != nil {
                    Button("Clear") {
                        withAnimation(.snappy) { rating = nil }
                    }
                    .font(.appSubheadline)
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove rating")
                }
            }
            .animation(.snappy, value: rating)

            Slider(value: sliderValue, in: Self.range) { isEditing in
                // Touching the slider is enough to rate, even without moving it.
                if isEditing, rating == nil {
                    rating = Self.range.lowerBound
                }
            }
            // Accent color once rated; muted while unrated so it doesn't look chosen.
            .tint(rating == nil ? Color.secondary : Color.accentColor)
            .accessibilityLabel("Rating")
            .accessibilityValue(rating.map { "\($0.ratingFormatted) out of 10" } ?? "Not rated")
        }
        .sensoryFeedback(.selection, trigger: wholeNumber) { old, new in
            old != nil && new != nil
        }
    }
}

#Preview("Not rated") {
    @Previewable @State var rating: Double? = nil
    RatingPicker(rating: $rating)
        .padding()
}

#Preview("Rated") {
    @Previewable @State var rating: Double? = 8.7
    RatingPicker(rating: $rating)
        .padding()
}
