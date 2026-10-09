//
//  RecipeDetailView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// Shows everything about one recipe, plus every time it has been cooked.
struct RecipeDetailView: View {
    let recipe: Recipe
    @State private var isShowingLogCook = false

    /// The recipe's cooks, newest first.
    private var sortedCooks: [Cook] {
        recipe.cooks.sorted { $0.date > $1.date }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(recipe.title)
                        .font(.title2)
                        .bold()

                    if let sourceURL = recipe.sourceURL {
                        // Make the source tappable if it's a valid web address.
                        if let url = URL(string: sourceURL), url.scheme != nil {
                            Link(sourceURL, destination: url)
                                .font(.subheadline)
                        } else {
                            Text(sourceURL)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Text(cookedText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Button {
                    isShowingLogCook = true
                } label: {
                    Label("I Made This", systemImage: "frying.pan")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section("Ingredients") {
                textOrPlaceholder(recipe.ingredients, placeholder: "No ingredients added.")
            }

            Section("Instructions") {
                textOrPlaceholder(recipe.instructions, placeholder: "No instructions added.")
            }

            Section("Cooking History") {
                if sortedCooks.isEmpty {
                    Text("You haven't cooked this yet.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(sortedCooks) { cook in
                        CookRow(cook: cook)
                    }
                }
            }
        }
        .navigationTitle(recipe.title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isShowingLogCook) {
            LogCookView(recipe: recipe)
        }
    }

    private var cookedText: String {
        let count = recipe.cooks.count
        return count == 1 ? "Cooked 1 time" : "Cooked \(count) times"
    }

    /// Shows the text, or a gray placeholder if the text is empty.
    @ViewBuilder
    private func textOrPlaceholder(_ text: String, placeholder: String) -> some View {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Text(placeholder)
                .foregroundStyle(.secondary)
        } else {
            Text(text)
        }
    }
}

/// A single entry in the Cooking History section.
private struct CookRow: View {
    let cook: Cook

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(cook.date, format: .dateTime.month().day().year())
                    .font(.headline)
                Spacer()
                Label("\(Int(cook.rating))/10", systemImage: "star.fill")
                    .font(.subheadline)
                    .foregroundStyle(.orange)
            }

            if !cook.notes.isEmpty {
                Text(cook.notes)
            }

            Label(
                cook.wouldMakeAgain ? "Would make again" : "Wouldn't make again",
                systemImage: cook.wouldMakeAgain ? "checkmark.circle.fill" : "xmark.circle"
            )
            .font(.subheadline)
            .foregroundStyle(cook.wouldMakeAgain ? .green : .secondary)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(
        title: "Spaghetti Carbonara",
        sourceURL: "https://example.com/carbonara",
        ingredients: "Spaghetti\nEggs\nPecorino\nGuanciale\nBlack pepper",
        instructions: "Cook pasta. Crisp guanciale. Toss with eggs and cheese off the heat."
    )
    container.mainContext.insert(recipe)
    container.mainContext.insert(
        Cook(recipe: recipe, rating: 8, notes: "Creamy! Use more pepper next time.", wouldMakeAgain: true)
    )
    return NavigationStack {
        RecipeDetailView(recipe: recipe)
    }
    .modelContainer(container)
}
