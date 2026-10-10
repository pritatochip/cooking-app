//
//  Profile.swift
//  CookingApp
//

import Foundation

/// A row in Supabase's `public.profiles` table. This lives only in Supabase —
/// it is not a SwiftData model and isn't stored with local recipes or cooks.
nonisolated struct Profile: Codable, Equatable, Sendable {
    /// The same UUID as the user's Supabase account.
    let id: UUID
    let username: String
    let displayName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case username
        case displayName = "display_name"
    }
}

extension Profile {
    static let usernameLength = 3...30

    /// The one consistent form of a username: no surrounding spaces,
    /// no leading "@", and lowercase. "  @Sally_Bakes " → "sally_bakes".
    static func normalizedUsername(_ input: String) -> String {
        var username = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while username.hasPrefix("@") {
            username.removeFirst()
        }
        return username.lowercased()
    }

    /// A friendly problem with a (normalized) username, or `nil` if it's fine.
    static func usernameProblem(_ username: String) -> String? {
        if username.isEmpty {
            return "Choose a username."
        }
        if !usernameLength.contains(username.count) {
            return "Usernames need \(usernameLength.lowerBound)–\(usernameLength.upperBound) characters."
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789._")
        if username.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            return "Usernames can only use letters, numbers, periods, and underscores."
        }
        return nil
    }
}
