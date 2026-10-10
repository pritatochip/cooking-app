//
//  AuthManager.swift
//  CookingApp
//

import Foundation
import Observation
import Supabase

/// Handles signing in and out with Supabase, and checks whether the signed-in
/// user has a profile. SwiftUI views read `phase` to decide what to show.
///
/// This only talks to Supabase Auth and the `profiles` table. It never reads,
/// changes, uploads, or deletes local SwiftData (recipes, cooks, dishes, photos).
@MainActor
@Observable
final class AuthManager {

    /// Where the user is in the sign-in flow.
    enum Phase: Equatable {
        /// Restoring the saved session or looking up the profile.
        case checking
        /// No one is signed in.
        case signedOut
        /// Signed in, but no profile has been created yet.
        case needsProfile
        /// Signed in with a profile — show the app.
        case ready
        /// Signed in, but we couldn't check for a profile (e.g. no connection).
        case profileUnavailable(message: String)
        /// Supabase isn't configured for this build; the app runs local-only.
        case notConfigured
    }

    private(set) var phase: Phase
    private(set) var profile: Profile?
    private(set) var userID: UUID?
    private(set) var email: String?

    /// `true` while signing in/up/out or saving a profile.
    private(set) var isWorking = false
    /// A friendly error for the current screen.
    var errorMessage: String?
    /// A friendly, non-error message (e.g. "Check your inbox to confirm…").
    var noticeMessage: String?

    private let client: SupabaseClient?
    private var authEventsTask: Task<Void, Never>?

    /// Remembers which account has already been confirmed to have a profile, so the
    /// app can open straight away on later launches — even offline — without
    /// waiting on the network. (A tiny UserDefaults value, not SwiftData.)
    private static let confirmedProfileUserKey = "auth.confirmedProfileUserID"

    init(client: SupabaseClient? = SupabaseService.client) {
        self.client = client
        phase = client == nil ? .notConfigured : .checking
    }

    // MARK: - Session

    /// Starts listening for sign-in/sign-out changes. The first event restores the
    /// session saved from the last launch (or reports that no one is signed in).
    func start() {
        guard authEventsTask == nil, let client else { return }
        authEventsTask = Task { [weak self] in
            for await (event, session) in client.auth.authStateChanges {
                await self?.handle(event, session: session)
            }
        }
    }

    private func handle(_ event: AuthChangeEvent, session: Session?) async {
        switch event {
        case .signedOut:
            didSignOut()
        case .passwordRecovery:
            break
        default:
            // .initialSession, .signedIn, .tokenRefreshed, .userUpdated, …
            if let session {
                await didAuthenticate(session.user)
            } else {
                didSignOut()
            }
        }
    }

    private func didAuthenticate(_ user: User) async {
        let isSameUser = userID == user.id
        userID = user.id
        email = user.email

        // Routine updates (like token refreshes) for the same user don't change anything.
        if isSameUser, phase == .ready || phase == .needsProfile { return }

        if UserDefaults.standard.string(forKey: Self.confirmedProfileUserKey) == user.id.uuidString {
            // We've seen this user's profile before: open the app right away,
            // and quietly refresh the profile in the background.
            phase = .ready
            await loadProfile(for: user.id)
        } else {
            phase = .checking
            await loadProfile(for: user.id)
        }
    }

    private func didSignOut() {
        userID = nil
        email = nil
        profile = nil
        UserDefaults.standard.removeObject(forKey: Self.confirmedProfileUserKey)
        phase = client == nil ? .notConfigured : .signedOut
    }

    // MARK: - Profile

    /// Looks up the signed-in user's row in `public.profiles`.
    private func loadProfile(for userID: UUID) async {
        guard let client else { return }
        do {
            let rows: [Profile] = try await client
                .from("profiles")
                .select("id, username, display_name")
                .eq("id", value: userID.uuidString.lowercased())
                .limit(1)
                .execute()
                .value

            guard self.userID == userID else { return }  // a different user signed in meanwhile
            if let existing = rows.first {
                profile = existing
                UserDefaults.standard.set(userID.uuidString, forKey: Self.confirmedProfileUserKey)
                phase = .ready
            } else {
                profile = nil
                UserDefaults.standard.removeObject(forKey: Self.confirmedProfileUserKey)
                phase = .needsProfile
            }
        } catch {
            guard self.userID == userID else { return }
            // If the app is already open (known profile), a failed background
            // refresh is fine — keep going. Otherwise, explain and offer a retry.
            if phase != .ready {
                phase = .profileUnavailable(message: Self.friendlyMessage(for: error))
            }
        }
    }

    /// Tries the profile lookup again (after a connection problem).
    func retryProfileLookup() async {
        guard let userID else { return }
        phase = .checking
        await loadProfile(for: userID)
    }

    /// Creates the signed-in user's profile.
    func createProfile(username rawUsername: String, displayName rawDisplayName: String) async {
        guard let client, let userID else { return }
        let username = Profile.normalizedUsername(rawUsername)
        if let problem = Profile.usernameProblem(username) {
            errorMessage = problem
            return
        }
        let displayName = rawDisplayName
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")

        struct NewProfile: Encodable, Sendable {
            let id: UUID
            let username: String
            let display_name: String
        }
        // If no display name is given, use the username so the profile always has a name to show.
        let row = NewProfile(id: userID, username: username, display_name: displayName.isEmpty ? username : displayName)

        isWorking = true
        errorMessage = nil
        defer { isWorking = false }

        do {
            try await client.from("profiles").insert(row).execute()
            profile = Profile(id: userID, username: row.username, displayName: row.display_name)
            UserDefaults.standard.set(userID.uuidString, forKey: Self.confirmedProfileUserKey)
            phase = .ready
        } catch let error as PostgrestError where error.code == "23505" {
            // Unique violation: either the username is taken, or this account
            // already has a profile (e.g. created a moment ago on another device).
            if error.message.contains("pkey") || error.details?.contains("(id)") == true {
                await loadProfile(for: userID)
            } else {
                errorMessage = "@\(username) is already taken. Try a different username."
            }
        } catch let error as PostgrestError where error.code == "23514" {
            errorMessage = "That username isn't allowed. Use \(Profile.usernameLength.lowerBound)–\(Profile.usernameLength.upperBound) letters, numbers, periods, or underscores."
        } catch {
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    // MARK: - Sign in, sign up, sign out

    func signIn(email rawEmail: String, password: String) async {
        guard let client else { return }
        let email = Self.normalizedEmail(rawEmail)
        guard Self.looksLikeEmail(email) else {
            errorMessage = "Enter a valid email address."
            return
        }
        guard !password.isEmpty else {
            errorMessage = "Enter your password."
            return
        }

        isWorking = true
        errorMessage = nil
        noticeMessage = nil
        defer { isWorking = false }

        do {
            // On success, the auth listener moves the app forward.
            try await client.auth.signIn(email: email, password: password)
        } catch {
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    func signUp(email rawEmail: String, password: String) async {
        guard let client else { return }
        let email = Self.normalizedEmail(rawEmail)
        guard Self.looksLikeEmail(email) else {
            errorMessage = "Enter a valid email address."
            return
        }
        guard password.count >= 6 else {
            errorMessage = "Choose a password with at least 6 characters."
            return
        }

        isWorking = true
        errorMessage = nil
        noticeMessage = nil
        defer { isWorking = false }

        do {
            let response = try await client.auth.signUp(email: email, password: password)
            if response.session == nil {
                // The project requires email confirmation before the first sign-in.
                noticeMessage = "Check your inbox at \(email) to confirm your account, then sign in."
            }
            // Otherwise the auth listener moves the app forward.
        } catch {
            errorMessage = Self.friendlyMessage(for: error)
        }
    }

    /// Signs out of Supabase. Local recipes, cooks, and photos are not touched.
    func signOut() async {
        guard let client else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await client.auth.signOut()
        } catch {
            // If the server can't be reached, still end the session on this device.
            try? await client.auth.signOut(scope: .local)
        }
        didSignOut()
    }

    // MARK: - Helpers

    private static func normalizedEmail(_ email: String) -> String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func looksLikeEmail(_ email: String) -> Bool {
        let parts = email.split(separator: "@")
        return parts.count == 2 && parts[1].contains(".") && !email.contains(" ")
    }

    /// Plain-language messages for Supabase errors.
    static func friendlyMessage(for error: Error) -> String {
        if let authError = error as? AuthError {
            switch authError.errorCode {
            case .invalidCredentials:
                return "That email and password don't match. Check them and try again."
            case .emailNotConfirmed:
                return "Please confirm your email first — check your inbox for the link."
            case .userAlreadyExists, .emailExists:
                return "An account with that email already exists. Try signing in instead."
            case .weakPassword:
                return "Choose a stronger password. \(authError.message)"
            case .overRequestRateLimit, .overEmailSendRateLimit:
                return "Too many attempts. Please wait a moment and try again."
            case .signupDisabled:
                return "New accounts can't be created right now."
            case .validationFailed:
                return "Check your email and password and try again."
            default:
                break
            }
        }
        if error is URLError {
            return "Couldn't connect. Check your internet connection and try again."
        }
        return "Something went wrong. Please try again."
    }
}
