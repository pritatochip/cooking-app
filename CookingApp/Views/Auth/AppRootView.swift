//
//  AppRootView.swift
//  CookingApp
//

import SwiftUI

/// Chooses the first screen: a loading view while the saved session is checked,
/// then sign-in, profile setup, or the app itself.
///
/// The app's SwiftData storage is set up above this view and is the same in every
/// state, so signing in or out never changes local recipes, cooks, or photos.
struct AppRootView: View {
    @State private var auth = AuthManager()

    var body: some View {
        Group {
            switch auth.phase {
            case .checking:
                LaunchLoadingView()
            case .signedOut:
                AuthView()
            case .needsProfile:
                ProfileSetupView()
            case .profileUnavailable(let message):
                ProfileUnavailableView(message: message)
            case .ready, .notConfigured:
                // Without a Supabase configuration, the app still works local-only.
                ContentView()
            }
        }
        .animation(.default, value: auth.phase)
        .environment(auth)
        .task {
            auth.start()
        }
    }
}

/// A calm placeholder while the session is restored, so the wrong screen never flashes.
private struct LaunchLoadingView: View {
    var body: some View {
        ProgressView()
            .controlSize(.large)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityLabel("Loading")
    }
}

/// Shown if we're signed in but couldn't check for a profile (usually no connection).
private struct ProfileUnavailableView: View {
    @Environment(AuthManager.self) private var auth
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't load your profile", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try Again") {
                Task { await auth.retryProfileLookup() }
            }
            .buttonStyle(.borderedProminent)

            Button("Sign Out") {
                Task { await auth.signOut() }
            }
        }
    }
}
