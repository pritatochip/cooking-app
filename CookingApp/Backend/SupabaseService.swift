//
//  SupabaseService.swift
//  CookingApp
//

import Foundation
import Supabase

/// The app's Supabase settings, read from Info.plist.
///
/// The values are filled in at build time from `Config/Secrets.xcconfig`
/// (via `Config/App.xcconfig`), so they're never written in Swift source.
/// Only the *publishable* key is used — never a secret or service-role key.
nonisolated struct SupabaseConfiguration: Sendable {
    let url: URL
    let publishableKey: String

    /// The configuration from the app's Info.plist, or `nil` if it hasn't been set up.
    static let current: SupabaseConfiguration? = {
        let info = Bundle.main.infoDictionary ?? [:]
        guard let urlString = (info["SupabaseURL"] as? String)?.trimmingCharacters(in: .whitespaces),
              let key = (info["SupabasePublishableKey"] as? String)?.trimmingCharacters(in: .whitespaces),
              !urlString.isEmpty, !key.isEmpty,
              // Still the template placeholders? Treat as not configured.
              !urlString.contains("your-project-ref"), !key.contains("your-key-here"),
              let url = URL(string: urlString.contains("://") ? urlString : "https://\(urlString)"),
              url.host() != nil else {
            return nil
        }
        return SupabaseConfiguration(url: url, publishableKey: key)
    }()
}

/// The one shared Supabase client for the whole app.
///
/// Use `SupabaseService.client` anywhere you need Supabase. It's `nil` until the
/// project's URL and publishable key are configured, so the rest of the app
/// keeps working offline either way. Nothing connects to Supabase until code
/// actually uses the client — this file alone doesn't sync or send any data.
nonisolated enum SupabaseService {
    static let client: SupabaseClient? = {
        guard let configuration = SupabaseConfiguration.current else {
            #if DEBUG
            print("Supabase isn't configured yet. Add your Project URL and publishable key to Config/Secrets.xcconfig.")
            #endif
            return nil
        }
        return SupabaseClient(
            supabaseURL: configuration.url,
            supabaseKey: configuration.publishableKey
        )
    }()

    /// Whether Supabase has been set up for this build.
    static var isConfigured: Bool {
        SupabaseConfiguration.current != nil
    }
}
