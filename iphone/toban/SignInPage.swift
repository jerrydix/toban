import AuthenticationServices
import SwiftUI
import TobanKit

struct SignInPage: View {
    @Environment(Session.self) private var session
    @State private var providers: [Provider] = []
    @State private var email = ""
    @State private var password = ""
    @State private var attempt = Attempt()
    @State private var isForgetful = false
    @State private var hasSentLink = false
    @FocusState private var field: Field?

    private enum Field { case email, password }

    var body: some View {
        NavigationStack {
            SignInForm(title: "Login to toban", attempt: attempt, providers: providers) {
                try await session.signInWithPasskey(visit: $0)
            } fields: {
                TextField("Email", text: $email)
                    .asEmail()
                    .focused($field, equals: .email)
                    .submitLabel(.next)
                    .onSubmit { field = .password }
                    .asLine()
                FieldDivider()
                SecureField("Password", text: $password)
                    .asPassword(.password)
                    .focused($field, equals: .password)
                    .submitLabel(.go)
                    .onSubmit(signIn)
                    .asLine()
            } below: {
                Button("Forgot password?") { isForgetful = true }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } button: {
                Button(action: signIn) { Text("Login") }
            } footer: {
                Text("Don't have an account?").foregroundStyle(.secondary)
                NavigationLink("Sign up") { SignUpPage(providers: providers) }
            }
        }
        .task {
            // The server decides which ones there are. Without a connection it
            // is asked again, as there is nothing here to try again with.
            while !Task.isCancelled {
                if let known = try? await session.providers() {
                    withAnimation { providers = known }
                    return
                }
                try? await Task.sleep(for: .seconds(5))
            }
        }
        .alert("Reset password", isPresented: $isForgetful) {
            TextField("Email", text: $email).asEmail()
            Button("Send reset link", action: sendLink)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter your email address and receive a link to reset your password.")
        }
        .alert("Check your email", isPresented: $hasSentLink) {
        } message: {
            Text("If there is an account with this address, a link is on its way.")
        }
    }

    private func signIn() {
        field = nil
        attempt.run { try await session.signIn(email: email.trimmed, password: password) }
    }

    private func sendLink() {
        attempt.run {
            try await session.requestPasswordReset(email: email.trimmed)
            hasSentLink = true
        }
    }
}

private struct SignUpPage: View {
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let providers: [Provider]
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var attempt = Attempt()
    @FocusState private var field: Field?

    private enum Field { case name, email, password }

    var body: some View {
        SignInForm(title: "Sign up to toban", attempt: attempt, providers: providers) {
            try await session.signUpWithPasskey(name: name.trimmed, email: email.trimmed, visit: $0)
        } fields: {
            TextField("Username", text: $name)
                .textContentType(.nickname)
                .focused($field, equals: .name)
                .submitLabel(.next)
                .onSubmit { field = .email }
                .asLine()
            FieldDivider()
            TextField("Email", text: $email)
                .asEmail()
                .focused($field, equals: .email)
                .submitLabel(.next)
                .onSubmit { field = .password }
                .asLine()
            FieldDivider()
            SecureField("Password", text: $password)
                .asPassword(.newPassword)
                .focused($field, equals: .password)
                .submitLabel(.go)
                .onSubmit(signUp)
                .asLine()
        } below: {
            Text("With a passkey you don't need a password.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
        } button: {
            Button(action: signUp) { Text("Sign up") }
        } footer: {
            Text("Already have an account?").foregroundStyle(.secondary)
            Button("Login") { dismiss() }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func signUp() {
        field = nil
        attempt.run {
            try await session.signUp(name: name.trimmed, email: email.trimmed, password: password)
        }
    }
}

private struct FieldDivider: View {
    var body: some View { Divider().padding(.leading, 16) }
}

extension View {
    /// One line of a form with several.
    fileprivate func asLine() -> some View {
        padding(.horizontal, 16).frame(minHeight: 50)
    }

    func asPassword(_ type: UITextContentType) -> some View {
        textContentType(type)
            // iOS may show a new password while it is typed, and then starts it
            // with a capital letter like any other text.
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }

    fileprivate func asEmail() -> some View {
        // Not as an email address: the one to sign in with is what passwords
        // are saved with.
        textContentType(.username)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
    }
}

/// One go at signing in, in whatever way.
@MainActor
@Observable
private final class Attempt {
    private(set) var isRunning = false
    private(set) var problem: SignInProblem?

    /// Set when the server wants to see a code as well.
    var first: CodeNeeded?

    func run(_ work: @escaping () async throws -> Void) {
        guard !isRunning else { return }
        isRunning = true
        withAnimation { problem = nil }
        Task {
            do {
                try await work()
            } catch where isCancelled(error) {
            } catch let error as CodeNeeded {
                first = error
            } catch {
                withAnimation { problem = SignInProblem(error) }
            }
            isRunning = false
        }
    }
}

/// Whether the user has changed their mind.
func isCancelled(_ error: any Error) -> Bool {
    error is CancellationError || (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
}

/// Shows a page and returns the address it sends the user back to.
private typealias Visit = @MainActor (URL) async throws -> URL

extension WebAuthenticationSession {
    /// Shows the page of a provider, or the one for passkeys, and returns the
    /// address it sends the user back to.
    func visit(_ page: URL) async throws -> URL {
        try await authenticate(
            using: page, callback: .customScheme(Session.returnScheme), additionalHeaderFields: [:])
    }
}

extension SignInProblem {
    var text: LocalizedStringKey {
        switch self {
        case .noConnection: "No connection to the server."
        case .wrongLogin: "Wrong email address or password."
        case .wrongPassword: "The current password is wrong."
        case .emailTaken: "There is already an account with this email address."
        case .emailInvalid: "Please enter a valid email address."
        case .passwordShort: "The password needs at least 8 characters."
        case .linkedElsewhere: "This account is already linked to another toban account."
        case .unknownPasskey: "This passkey does not belong to any toban account."
        case .hasPasskey: "This device already has a passkey for your account."
        case .noPasskeys: "This device does not support passkeys."
        case .wrongCode: "This code is not right."
        case .tooManyCodes: "Too many wrong codes. Please wait a while and try again."
        case .tooLate: "That took too long. Please sign in again."
        case .somethingWrong: "Something went wrong"
        }
    }
}

extension Image {
    static let passkey = Image(systemName: "person.badge.key.fill")
}

extension Provider {
    var icon: Image {
        switch id {
        case "google": Image(.google)
        case "github": Image(.gitHub)
        case "apple": Image(systemName: "apple.logo")
        default: Image(systemName: "key")
        }
    }
}

/// What signing in and signing up look like.
private struct SignInForm<Fields: View, Below: View, Action: View, Footer: View>: View {
    @Environment(Session.self) private var session
    let title: LocalizedStringKey
    @Bindable var attempt: Attempt
    let providers: [Provider]
    let usePasskey: (@escaping Visit) async throws -> Void
    @ViewBuilder let fields: Fields
    @ViewBuilder let below: Below
    @ViewBuilder let button: Action
    @ViewBuilder let footer: Footer

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(.logo)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 112, height: 112)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 8)
                if session.openedInvite != nil {
                    Label(
                        "You have an invite to a shared apartment. Log in or sign up to join it.",
                        systemImage: "envelope.open"
                    )
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .card()
                }
                VStack(spacing: 0) {
                    fields
                }
                .background(.row, in: .rect(cornerRadius: 26, style: .continuous))
                below
                if let problem = attempt.problem {
                    Label(problem.text, systemImage: "exclamationmark.circle")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                button
                    .buttonStyle(WideButtonStyle(isProminent: true, isBusy: attempt.isRunning))
                ProviderButtons(providers: providers, attempt: attempt, usePasskey: usePasskey)
                HStack(spacing: 5) { footer }
                    .font(.subheadline)
                    .padding(.top, 8)
                LegalLinks()
            }
            .frame(maxWidth: 400)
            .padding(24)
            .frame(maxWidth: .infinity)
            .disabled(attempt.isRunning)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .background(.page)
        .sheet(isPresented: Binding { attempt.first != nil } set: { if !$0 { attempt.first = nil } }) {
            CodePage(title: "Enter Your Code", action: "Login") { [first = attempt.first] code in
                if let first { try await session.enter(code: code, after: first) }
            }
        }
    }
}

/// Where an account can be created, people have to be able to read these first.
private struct LegalLinks: View {
    var body: some View {
        ViewThatFits {
            HStack(spacing: 8) {
                WebPageLink("Privacy Policy", page: "privacy", reach: 14)
                Text(verbatim: "·").accessibilityHidden(true)
                WebPageLink("Terms of Use", page: "terms", reach: 14)
            }
            VStack(spacing: 16) {
                WebPageLink("Privacy Policy", page: "privacy", reach: 8)
                WebPageLink("Terms of Use", page: "terms", reach: 8)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .tint(.secondary)
    }
}

private struct WideButtonStyle: ButtonStyle {
    var isProminent = false
    var isBusy = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .opacity(isBusy ? 0 : 1)
            .overlay { if isBusy { ProgressView().tint(.onAccent) } }
            .frame(maxWidth: .infinity, minHeight: 50)
            .foregroundStyle(isProminent ? Color.onAccent : .primary)
            .background(isProminent ? Color.accentColor : .row, in: .capsule)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// The ways to sign in without a password.
private struct ProviderButtons: View {
    @Environment(Session.self) private var session
    @Environment(\.webAuthenticationSession) private var browser
    let providers: [Provider]
    let attempt: Attempt
    let usePasskey: (@escaping Visit) async throws -> Void

    var body: some View {
        HStack {
            VStack { Divider() }
            Text("Or continue with")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize()
            VStack { Divider() }
        }
        .padding(.vertical, 4)
        Button {
            attempt.run { try await usePasskey { try await browser.visit($0) } }
        } label: {
            HStack(spacing: 10) {
                Image.passkey.resizable().scaledToFit().frame(width: 22, height: 22)
                Text("Passkey")
            }
        }
        .buttonStyle(WideButtonStyle())
        ForEach(providers) { provider in
            Button {
                attempt.run {
                    try await session.signIn(with: provider) { try await browser.visit($0) }
                }
            } label: {
                HStack(spacing: 10) {
                    provider.icon.resizable().scaledToFit().frame(width: 22, height: 22)
                    Text(verbatim: provider.name)
                }
            }
            .buttonStyle(WideButtonStyle())
        }
    }
}
