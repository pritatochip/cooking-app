//
//  RecipeDetailsViews.swift
//  CookingApp
//

import SwiftUI
import SwiftData

// MARK: - Display

/// One labeled time, e.g. "Prep 20 min".
struct RecipeTimeItem: Identifiable, Hashable {
    let label: String
    let minutes: Int
    var id: String { label }
}

extension RecipeVersion {
    /// The times worth showing, in reading order. Unknown or zero times are left out.
    ///
    /// Total is shown when it was stated explicitly, or when it adds up two or
    /// more parts — a lone "Cook 30 min · Total 30 min" would just repeat itself.
    var displayTimes: [RecipeTimeItem] {
        var items: [RecipeTimeItem] = []
        if let prepTimeMinutes, prepTimeMinutes > 0 {
            items.append(RecipeTimeItem(label: "Prep", minutes: prepTimeMinutes))
        }
        if let cookTimeMinutes, cookTimeMinutes > 0 {
            items.append(RecipeTimeItem(label: "Cook", minutes: cookTimeMinutes))
        }
        if let additionalTimeMinutes, additionalTimeMinutes > 0 {
            items.append(RecipeTimeItem(label: additionalTimeLabel ?? "Rest", minutes: additionalTimeMinutes))
        }
        if let total = effectiveTotalTimeMinutes, total > 0,
           totalTimeMinutes != nil || items.count >= 2 {
            items.append(RecipeTimeItem(label: "Total", minutes: total))
        }
        return items
    }
}

/// Yield and times as one left-aligned line that wraps item by item, e.g.
/// "Serves 4   Prep 15 min   Cook 35 min   Total 50 min".
/// Shows only what's known, and nothing at all when nothing is.
/// Used by Recipe Detail and Version Detail, so they always match.
struct RecipeMetadataView: View {
    let version: RecipeVersion

    var body: some View {
        let yield = version.yieldDisplay
        let times = version.displayTimes

        if yield != nil || !times.isEmpty {
            FlowLayout(horizontalSpacing: 18, verticalSpacing: 6) {
                if let yield {
                    MetadataItem(label: yield.label, value: yield.value)
                }
                ForEach(times) { item in
                    MetadataItem(label: item.label, value: RecipeDuration.format(minutes: item.minutes))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}

/// "Prep 15 min": a quiet label and its value.
private struct MetadataItem: View {
    let label: String?
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if let label {
                Text(label)
                    .font(.appSubheadline)
                    .foregroundStyle(.secondary)
            }
            Text(value)
                .font(.appLabel)
        }
    }
}

/// Lays out views left to right, starting a new line when the next one
/// doesn't fit. A view wider than the whole line is given the full width to wrap in.
private struct FlowLayout: Layout {
    var horizontalSpacing: CGFloat
    var verticalSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(maxWidth: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let arrangement = arrange(maxWidth: bounds.width, subviews: subviews)
        for (subview, frame) in zip(subviews, arrangement.frames) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size)
            )
        }
    }

    private func arrange(maxWidth: CGFloat, subviews: Subviews) -> (frames: [CGRect], size: CGSize) {
        var frames: [CGRect] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        var widestLine: CGFloat = 0

        for subview in subviews {
            let ideal = subview.sizeThatFits(.unspecified)
            let size = ideal.width > maxWidth
                ? subview.sizeThatFits(ProposedViewSize(width: maxWidth, height: nil))
                : ideal

            if x > 0, x + size.width > maxWidth {
                // Start a new line.
                y += lineHeight + verticalSpacing
                x = 0
                lineHeight = 0
            }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
            widestLine = max(widestLine, x - horizontalSpacing)
        }
        return (frames, CGSize(width: widestLine, height: y + lineHeight))
    }
}

// MARK: - Editing

/// Form rows for yield and times. Used in Review Recipe and Edit Recipe.
struct RecipeDetailsFields: View {
    @Binding var details: RecipeDetailsDraft

    var body: some View {
        YieldFields(details: $details)
        MinutesField(label: "Prep", minutes: $details.prepTimeMinutes)
        MinutesField(label: "Cook", minutes: $details.cookTimeMinutes)
        MinutesField(label: "Rest / chill", minutes: $details.additionalTimeMinutes)
        MinutesField(
            label: "Total",
            minutes: $details.totalTimeMinutes,
            calculatedMinutes: details.calculatedTotalMinutes
        )
    }
}

/// Yield entry that reads like the result: "Serves [4]" or "Makes [18] [cookies]",
/// with Other for wording that doesn't fit, like "Makes one 9-inch pie".
private struct YieldFields: View {
    @Binding var details: RecipeDetailsDraft

    /// Text was typed in the amount but isn't a number we can read.
    private var amountIsUnreadable: Bool {
        details.yieldKind != .other
            && ImportDraft.clean(details.yieldAmountText) != nil
            && RecipeYield.parseAmount(details.yieldAmountText) == nil
    }

    var body: some View {
        Picker("Yield", selection: $details.yieldKind) {
            ForEach(RecipeDetailsDraft.YieldKind.allCases, id: \.self) { kind in
                Text(kind.label).tag(kind)
            }
        }
        .pickerStyle(.segmented)

        // Laid out like the time rows: label on the left, value on the right.
        switch details.yieldKind {
        case .serves:
            LabeledContent("Serves") {
                amountField(prompt: "e.g. 2")
                    .multilineTextAlignment(.trailing)
            }
        case .makes:
            LabeledContent {
                amountField(prompt: "e.g. 12")
                    .multilineTextAlignment(.trailing)
                    // Leaves room for the "Shows as" line beside it.
                    .frame(maxWidth: 80)
            } label: {
                Text("Makes")
                // e.g. "Shows as: Makes 18 cookies", from the same formatter as the recipe.
                if let preview = details.yieldPreview {
                    Text("Shows as: \(preview.text)")
                }
            }
            LabeledContent("Item") {
                TextField("Item", text: $details.yieldUnit, prompt: Text("e.g. cookies"))
                    .multilineTextAlignment(.trailing)
            }
        case .other:
            TextField("Yield", text: $details.yieldText, prompt: Text("e.g. Makes one 9-inch pie"), axis: .vertical)
        }

        if amountIsUnreadable {
            Text("Enter a number, like 4 or 4–6.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func amountField(prompt: String) -> some View {
        TextField("Amount", text: $details.yieldAmountText, prompt: Text(prompt))
            .keyboardType(.numbersAndPunctuation)
    }
}

/// A time entered in minutes, with a friendly "1 hr 20 min" shown beneath
/// the label once it's an hour or more.
private struct MinutesField: View {
    let label: String
    @Binding var minutes: Int?
    /// For Total: the sum of the other times, shown when no total is entered.
    var calculatedMinutes: Int?

    /// Edits the number as text so it updates as the user types.
    /// Blank means "not known"; only digits are kept.
    private var text: Binding<String> {
        Binding(
            get: { minutes.map(String.init) ?? "" },
            set: { newValue in
                let digits = String(newValue.filter(\.isASCIIDigit).prefix(4))
                minutes = Int(digits)
            }
        )
    }

    private var hint: String? {
        if let minutes {
            return minutes >= 60 ? RecipeDuration.format(minutes: minutes) : nil
        }
        if let calculatedMinutes, calculatedMinutes > 0 {
            return "Calculated: \(RecipeDuration.format(minutes: calculatedMinutes))"
        }
        return nil
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: 4) {
                TextField(label, text: text, prompt: Text(calculatedMinutes.map(String.init) ?? "–"))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                Text("min")
                    .foregroundStyle(.secondary)
            }
        } label: {
            Text(label)
            if let hint {
                Text(hint)
            }
        }
    }
}

private extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}

// MARK: - Previews

/// Sample versions covering each kind of yield.
@MainActor
private func previewVersions(in container: ModelContainer) -> [(String, RecipeVersion)] {
    func version(
        amount: Double? = nil, unit: String? = nil, text: String? = nil,
        prep: Int? = nil, cook: Int? = nil, rest: Int? = nil
    ) -> RecipeVersion {
        let version = RecipeVersion(versionNumber: 1, ingredients: "", instructions: "")
        container.mainContext.insert(version)
        version.yieldAmount = amount
        version.yieldUnit = unit
        version.yieldText = text
        version.prepTimeMinutes = prep
        version.cookTimeMinutes = cook
        version.additionalTimeMinutes = rest
        return version
    }
    return [
        ("Servings", version(amount: 4, unit: "servings", prep: 15, cook: 35)),
        ("Cookies", version(amount: 18, unit: "cookies", prep: 20, cook: 12, rest: 60)),
        ("Loaf", version(amount: 1, unit: "loaf", prep: 25, cook: 55)),
        ("Raw text only", version(text: "makes one 9-inch pie.", cook: 50)),
        ("Serving value 4, no unit", version(amount: 4, prep: 10)),
        ("Raw \"4\" (earlier free-text field)", version(text: "4")),
        ("Raw \"4 servings\"", version(text: "4 servings")),
        ("Raw \"24 cookies\"", version(text: "24 cookies")),
        ("Missing yield", version(prep: 10, cook: 20)),
    ]
}

#Preview("Recipe metadata") {
    let container = try! ModelContainer(for: RecipeVersion.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    ScrollView {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(previewVersions(in: container), id: \.0) { name, version in
                VStack(alignment: .leading, spacing: 6) {
                    Text(name)
                        .font(.appCaption)
                        .foregroundStyle(.tertiary)
                    RecipeMetadataView(version: version)
                }
            }
        }
        .padding(20)
    }
    .modelContainer(container)
}

#Preview("Yield & time fields") {
    @Previewable @State var serves = RecipeDetailsDraft(yieldAmountText: "4", prepTimeMinutes: 15, cookTimeMinutes: 35)
    @Previewable @State var makes = RecipeDetailsDraft(yieldKind: .makes, yieldAmountText: "18", yieldUnit: "cookies", cookTimeMinutes: 80)
    @Previewable @State var other = RecipeDetailsDraft(yieldKind: .other, yieldText: "Makes one 9-inch pie")
    @Previewable @State var emptyServes = RecipeDetailsDraft()
    @Previewable @State var emptyMakes = RecipeDetailsDraft(yieldKind: .makes)
    Form {
        Section("Empty (placeholders)") {
            YieldFields(details: $emptyServes)
            YieldFields(details: $emptyMakes)
        }
        Section("Serves") { RecipeDetailsFields(details: $serves) }
        Section("Makes") { RecipeDetailsFields(details: $makes) }
        Section("Other") { RecipeDetailsFields(details: $other) }
    }
}
