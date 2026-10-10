//
//  ContentView.swift
//  CookingApp
//
//  Created by Priscilla Jia on 10/9/26.
//

import SwiftUI
import SwiftData

/// The app's top level: a tab bar with Cooking Feed and Recipes.
struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Cooking Feed", systemImage: "flame") {
                HomeView()
            }
            Tab("Recipes", systemImage: "book.closed") {
                RecipeLibraryView()
            }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}
