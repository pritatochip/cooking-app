//
//  AccountMenu.swift
//  CookingApp
//

import SwiftUI

/// A small account button for the toolbar (temporary, for testing sign-out).
/// Shows who's signed in and offers Sign Out. Hidden when no one is signed in.
struct AccountMenu: View {
    /// Optional so screens and previews without sign-in still work.
    @Environment(AuthManager.self) private var auth: AuthManager?
    @State private var isConfirmingSignOut = false

    var body: some View {
        if let auth, auth.phase == .ready {
            Menu {
                if let profile = auth.profile {
                    Section("@\(profile.username)") {}
                } else if let email = auth.email {
                    Section(email) {}
                }
                Button("Sign Out", systemImage: "rectangle.portrait.and.arrow.right") {
                    isConfirmingSignOut = true
                }
            } label: {
                Label("Account", systemImage: "person.crop.circle")
            }
            .confirmationDialog("Sign out?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
                Button("Sign Out", role: .destructive) {
                    Task { await auth.signOut() }
                }
            } message: {
                Text("Your recipes, cooking logs, and photos will stay on this iPhone.")
            }
        }
    }
}
