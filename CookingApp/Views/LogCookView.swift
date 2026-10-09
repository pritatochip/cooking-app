//
//  LogCookView.swift
//  CookingApp
//

import SwiftUI
import SwiftData

/// A form for logging one time the user cooked a recipe. Presented as a sheet.
struct LogCookView: View {
    let recipe: Recipe

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var date = Date.now
    @State private var rating = 5
    @State private var notes = ""
    @State private var wouldMakeAgain = true

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                }

                Section("Rating") {
                    Stepper(value: $rating, in: 1...10) {
                        Label("\(rating)/10", systemImage: "star.fill")
                    }
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 120)
                }

                Section {
                    Toggle("Would make again", isOn: $wouldMakeAgain)
                }
            }
            .navigationTitle("Log a Cook")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save()
                    }
                }
            }
        }
    }

    /// Creates a Cook linked to this recipe, saves it, and closes the sheet.
    private func save() {
        let cook = Cook(
            recipe: recipe,
            date: date,
            rating: Double(rating),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            wouldMakeAgain: wouldMakeAgain
        )
        modelContext.insert(cook)
        dismiss()
    }
}

#Preview {
    let container = try! ModelContainer(
        for: Recipe.self, Cook.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )
    let recipe = Recipe(title: "Spaghetti Carbonara")
    container.mainContext.insert(recipe)
    return LogCookView(recipe: recipe)
        .modelContainer(container)
}
