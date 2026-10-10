//
//  ProfileSetupView.swift
//  CookingApp
//

import SwiftUI

/// Shown once, after signing in, when the account doesn't have a profile yet.
struct ProfileSetupView: View {
    @Environment(AuthManager.self) private var auth

    private enum Field { case username, displayName }

    @State private var username = ""
    @State private var displayName = ""
    @FocusState private var focusedField: Field?

    private var normalizedUsername: String {
        Profile.normalizedUsername(username)
    }

    private var canSubmit: Bool {
        !auth.isWorking && Profile.usernameProblem(normalizedUsername) == nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Set up your profile")
                        .font(.appLargeTitle)
                    Text("Choose how you'll appear. You can add more later.")
                        .font(.appBody)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 40)

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 2) {
                        Text("@")
                            .font(.appBody)
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        TextField("username", text: $username)
                            .textContentType(.nickname)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.next)
                            .focused($focusedField, equals: .username)
                            .onSubmit { focusedField = .displayName }
                            .accessibilityLabel("Username")
                    }
                    .authFieldStyle()

                    // Show the exact username that will be saved, or what's wrong with it.
                    Group {
                        if username.isEmpty {
                            Text("Letters, numbers, periods, and underscores.")
                        } else if let problem = Profile.usernameProblem(normalizedUsername) {
                            Text(problem)
                        } else {
                            Text("You'll be @\(normalizedUsername)")
                        }
                    }
                    .font(.appFootnote)
                    .foregroundStyle(.secondary)

                    TextField("Display name", text: $displayName)
                        .textContentType(.name)
                        .submitLabel(.done)
                        .focused($focusedField, equals: .displayName)
                        .onSubmit(submit)
                        .authFieldStyle()
                        .padding(.top, 8)
                }

                if let error = auth.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.appSubheadline)
                        .foregroundStyle(.red)
                }

                Button(action: submit) {
                    HStack(spacing: 8) {
                        if auth.isWorking {
                            ProgressView()
                                .tint(.white)
                        }
                        Text("Continue")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!canSubmit)

                if let email = auth.email {
                    Button("Not \(email)? Sign Out") {
                        Task { await auth.signOut() }
                    }
                    .font(.appSubheadline)
                    .frame(maxWidth: .infinity)
                    .disabled(auth.isWorking)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            auth.errorMessage = nil
            focusedField = .username
        }
        .onChange(of: username) {
            auth.errorMessage = nil
        }
    }

    private func submit() {
        guard canSubmit else { return }
        focusedField = nil
        Task {
            await auth.createProfile(username: username, displayName: displayName)
        }
    }
}

#Preview {
    ProfileSetupView()
        .environment(AuthManager(client: nil))
}
