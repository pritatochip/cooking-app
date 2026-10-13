//
//  HomeView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A casual feed of everything the user has made, newest first — with or without a recipe.
struct HomeView: View {
    @Query(sort: \Cook.date, order: .reverse) private var cooks: [Cook]

    @State private var isShowingQuickLog = false
    @State private var cookBeingEdited: Cook?
    @State private var isShowingSettings = false

    var body: some View {
        NavigationStack {
            Group {
                if cooks.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing logged yet", systemImage: "fork.knife")
                    } description: {
                        Text("Snap what you made — a recipe isn't required.")
                    } actions: {
                        Button("Log Food") {
                            isShowingQuickLog = true
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(cooks) { cook in
                                Button {
                                    cookBeingEdited = cook
                                } label: {
                                    // The entry sets its own side padding so photos can
                                    // run nearly the full width of the screen.
                                    CookEntryView(cook: cook, style: .feed)
                                        .padding(.vertical, 22)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if cook != cooks.last {
                                    Divider()
                                        .padding(.horizontal, 20)
                                }
                            }
                        }
                    }
                }
            }
            .appScreenBackground()
            .navigationTitle("Cooking Feed")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") {
                        isShowingSettings = true
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Log Food", systemImage: "plus") {
                        isShowingQuickLog = true
                    }
                }
            }
            .sheet(isPresented: $isShowingQuickLog) {
                AddToFeedView()
            }
            .sheet(item: $cookBeingEdited) { cook in
                CookFormView(cook: cook)
            }
            .sheet(isPresented: $isShowingSettings) {
                SettingsView()
            }
        }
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
    let cook = Cook(note: "day 5 somehow still good")
    context.insert(cook)
    cook.dish = dish

    let recipe = Recipe(title: "Apple Cider Cookies", ingredients: "Flour", instructions: "Bake")
    context.insert(recipe)
    recipe.createFirstVersionIfNeeded(in: context)
    recipe.createDishIfNeeded(in: context)
    let recipeCook = Cook(
        recipe: recipe,
        recipeVersion: recipe.currentVersion,
        date: .now.addingTimeInterval(-86_400),
        rating: 9.2,
        note: "Less sugar this time. Best batch yet."
    )
    context.insert(recipeCook)
    recipeCook.dish = recipe.dish
    return HomeView()
        .modelContainer(container)
}
