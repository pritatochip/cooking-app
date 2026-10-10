//
//  AppTheme.swift
//  CookingApp
//

import SwiftUI

/// The app's few custom colors, kept in one place.
///
/// Light mode uses the standard system background. Dark mode uses a calm,
/// very subtle midnight-navy-to-black atmosphere instead of flat black.
/// Text and content surfaces keep using semantic system colors, so contrast
/// and accessibility settings behave as usual.
enum AppTheme {
    /// Top of the dark background: a deep, desaturated midnight navy.
    static let midnight = Color(red: 0.055, green: 0.070, blue: 0.118)
    /// Middle of the dark background: near-black charcoal with a hint of blue.
    static let charcoal = Color(red: 0.027, green: 0.031, blue: 0.051)
    /// Bottom of the dark background.
    static let night = Color.black
    /// A faint glow near the top of the screen, just enough to add depth.
    static let glow = Color(red: 0.13, green: 0.18, blue: 0.30).opacity(0.28)
}

/// The full-screen background for major screens.
struct AppBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        if colorScheme == .dark {
            ZStack {
                LinearGradient(
                    colors: [AppTheme.midnight, AppTheme.charcoal, AppTheme.night],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [AppTheme.glow, .clear],
                    center: .top,
                    startRadius: 0,
                    endRadius: 520
                )
            }
            .ignoresSafeArea()
        } else {
            Color(.systemBackground)
                .ignoresSafeArea()
        }
    }
}

extension View {
    /// Puts `AppBackground` behind a screen. Scrolling content and lists are made
    /// transparent so the background shows through; their content is unchanged.
    func appScreenBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
    }
}
