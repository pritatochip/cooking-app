//
//  AppAppearance.swift
//  CookingApp
//

import SwiftUI

/// The user's choice of light or dark appearance, stored on this device only.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    /// The UserDefaults key the choice is saved under (via `@AppStorage`).
    static let storageKey = "appAppearance"

    var id: Self { self }

    var label: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    /// The color scheme to force, or `nil` to follow the iPhone's setting.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
