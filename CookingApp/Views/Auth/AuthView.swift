//
//  AuthView.swift
//  CookingApp
//

import SwiftUI

/// Sign in, or create an account, with email and password.
struct AuthView: View {
    @Environment(AuthManager.self) private var auth

    private enum Mode: String, CaseIterable, Identifiable {
        case signIn = "Sign In"
        case createAccount = "Create Account"
        var id: Self { self }
    }

    private enum Field { case email, password }

    @State private var mode: Mode = .signIn
    @State private var email = ""
    @State private var password = ""
    @FocusState private var focusedField: Field?

    private var canSubmit: Bool {
        !auth.isWorking
            && !email.trimmingCharacters(in: .whitespaces).isEmpty
            && !password.isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "fork.knife")
                        .font(.largeTitle)
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                    Text(mode == .signIn ? "Welcome back" : "Create your account")
                        .font(.appLargeTitle)
                    Text("Sign in to set up your profile. Your recipes and cooking logs stay on this iPhone.")
                        .font(.appBody)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 40)

                Picker("Mode", selection: $mode) {
                    ForEach(Mode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                VStack(spacing: 12) {
                    TextField("Email", text: $email)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focusedField, equals: .email)
                        .onSubmit { focusedField = .password }
                        .authFieldStyle()

                    SecureField("Password", text: $password)
                        // Lets iOS offer saved passwords, or suggest a strong new one.
                        .textContentType(mode == .signIn ? .password : .newPassword)
                        .submitLabel(.go)
                        .focused($focusedField, equals: .password)
                        .onSubmit(submit)
                        .authFieldStyle()

                    if mode == .createAccount {
                        Text("Use at least 6 characters.")
                            .font(.appFootnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                if let error = auth.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.appSubheadline)
                        .foregroundStyle(.red)
                }
                if let notice = auth.noticeMessage {
                    Label(notice, systemImage: "envelope")
                        .font(.appSubheadline)
                        .foregroundStyle(.secondary)
                }

                Button(action: submit) {
                    HStack(spacing: 8) {
                        if auth.isWorking {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(mode.rawValue)
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!canSubmit)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .onChange(of: mode) {
            auth.errorMessage = nil
            auth.noticeMessage = nil
        }
    }

    private func submit() {
        guard canSubmit else { return }
        focusedField = nil
        Task {
            switch mode {
            case .signIn:
                await auth.signIn(email: email, password: password)
            case .createAccount:
                await auth.signUp(email: email, password: password)
                // If the account needs email confirmation, switch to Sign In for later.
                if auth.noticeMessage != nil {
                    password = ""
                    mode = .signIn
                }
            }
        }
    }
}

extension View {
    /// The rounded field style used on the sign-in and profile screens.
    func authFieldStyle() -> some View {
        self
            .font(.appBody)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    AuthView()
        .environment(AuthManager(client: nil))
}
