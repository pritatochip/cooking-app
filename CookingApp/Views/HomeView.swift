//
//  HomeView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Everything the user has made, newest first — with or without a recipe.
struct HomeView: View {
    @Query(sort: \Cook.date, order: .reverse) private var cooks: [Cook]

    @State private var isShowingQuickLog = false
    @State private var cookBeingEdited: Cook?
    /// A just-logged cook with recipe changes, waiting for the sheet to close.
    @State private var justLoggedCook: Cook?
    /// Set to show the "Keep these changes for next time?" prompt.
    @State private var cookToOfferNewVersion: Cook?

    var body: some View {
        NavigationStack {
            Group {
                if cooks.isEmpty {
                    ContentUnavailableView(
                        "Nothing logged yet",
                        systemImage: "fork.knife",
                        description: Text("Tap + to log something you made.")
                    )
                } else {
                    List(cooks) { cook in
                        Button {
                            cookBeingEdited = cook
                        } label: {
                            HomeCookRow(cook: cook)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Log Food", systemImage: "plus") {
                        isShowingQuickLog = true
                    }
                }
            }
            .sheet(isPresented: $isShowingQuickLog, onDismiss: {
                // Ask about keeping recipe changes only after the sheet has closed.
                cookToOfferNewVersion = justLoggedCook
                justLoggedCook = nil
            }) {
                QuickLogView { cook in
                    if cook.canBecomeRecipeVersion {
                        justLoggedCook = cook
                    }
                }
            }
            .sheet(item: $cookBeingEdited) { cook in
                CookFormView(cook: cook)
            }
            .keepChangesPrompt(for: $cookToOfferNewVersion)
        }
    }
}

/// One entry in the Home feed.
private struct HomeCookRow: View {
    let cook: Cook

    /// Only mention the version when the recipe has more than one.
    private var versionText: String? {
        guard let version = cook.recipeVersion,
              let recipe = cook.recipe,
              recipe.versions.count > 1 else { return nil }
        return "Version \(version.versionNumber)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(cook.displayName)
                    .font(.headline)
                if let versionText {
                    Text(versionText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }

            if let photoFilename = cook.photoFilename {
                CookPhotoView(filename: photoFilename)
            }

            if let ratingText = cook.ratingText {
                Label(ratingText, systemImage: "star.fill")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }

            if let caption = cook.caption {
                Text("“\(caption)”")
            }

            Text(dayText)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
    }

    /// "Today", "Yesterday", or a date like "Oct 9, 2026".
    private var dayText: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(cook.date) { return "Today" }
        if calendar.isDateInYesterday(cook.date) { return "Yesterday" }
        return cook.date.formatted(.dateTime.month().day().year())
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self, Dish.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let context = container.mainContext
    let dish = Dish(name: "Ground Beef & Rice")
    context.insert(dish)
    let cook = Cook(caption: "Day 5 lol")
    context.insert(cook)
    cook.dish = dish
    return HomeView()
        .modelContainer(container)
}
