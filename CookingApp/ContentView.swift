//
//  ContentView.swift
//  CookingApp
//
//  Created by Priscilla Jia on 10/9/26.
//

import SwiftUI
import SwiftData

/// The app's top level: a tab bar with Home and Recipe Box.
struct ContentView: View {
    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") {
                HomeView()
            }
            Tab("Recipe Box", systemImage: "book") {
                RecipeLibraryView()
            }
        }
    }
}

#Preview {
    ContentView()
        .modelContainer(for: [Recipe.self, Cook.self, Dish.self], inMemory: true)
}
