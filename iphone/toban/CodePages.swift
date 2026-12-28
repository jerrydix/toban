import SwiftUI
import TobanKit

/// Asks for a code from the authenticator app, or a recovery code, until `use`
/// takes it.
struct CodePage: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let action: LocalizedStringKey
    let use: (String) async throws -> Void
    @State private var code = ""
    @State private var isRecovery = false
    @State private var isBusy = false
    @State private var problem: LocalizedStringKey?
    @FocusState private var focus: Field?

    private enum Field { case code, recovery }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if isRecovery {
                        TextField("Recovery code", text: $code, prompt: Text(verbatim: "abcde-fghjk"))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($focus, equals: .recovery)
                            .submitLabel(.done)
                            .onSubmit(send)
                            .onAppear { focus = .recovery }
                    } else {
                        CodeField(code: $code, send: send)
                            .focused($focus, equals: .code)
                            .onAppear { focus = .code }
                    }
                } footer: {
                    if let problem {
                        Text(problem).foregroundStyle(.red)
                    } else if isRecovery {
                        Text("Enter one of the recovery codes that you saved.")
                    } else {
                        Text("Your authenticator app shows it.")
                    }
                }
                .listRowBackground(Color.row)
                if !isRecovery {
                    Section {
                        Button("Use a Recovery Code") {
                            isRecovery = true
                            code = ""
                            problem = nil
                        }
                    }
                    .listRowBackground(Color.row)
                }
            }
            .tobanList()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetButtons(isSaving: isBusy, canSave: !code.isBlank, action: action, save: send) }
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(isBusy)
    }

    private func send() {
        guard !code.isBlank, !isBusy else { return }
        isBusy = true
        problem = nil
        Task {
            do {
                try await use(code)
                dismiss()
            } catch {
                problem = SignInProblem(error).text
                if !isRecovery { code = "" }
            }
            isBusy = false
        }
    }
}

/// For the six digits of an authenticator app. iOS fills them in if they are
/// kept in its own Passwords app.
private struct CodeField: View {
    @Binding var code: String
    let send: () -> Void

    var body: some View {
        TextField("Code", text: $code)
            .textContentType(.oneTimeCode)
            .keyboardType(.numberPad)
            .monospacedDigit()
            // That keyboard has no key to finish with. During the update itself
            // `send` would still see the old code.
            .onChange(of: code) { if code.count(where: \.isNumber) == 6 { Task { send() } } }
    }
}

/// Sets up an authenticator app, checks that it worked, and then shows the
/// recovery codes.
struct CodeSetupPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    let session: Session
    let setup: CodeSetup
    @State private var code = ""
    @State private var isBusy = false
    @State private var problem: LocalizedStringKey?
    @State private var recovery: [String]?
    @State private var hasCopied = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    if let recovery { codes(recovery) } else { steps }
                }
                .listRowBackground(Color.row)
            }
            .tobanList()
            .navigationTitle(recovery == nil ? "Two-Factor Codes" : "Recovery Codes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if recovery == nil {
                    SheetButtons(isSaving: isBusy, canSave: !code.isBlank, action: "Turn On", save: confirm)
                } else {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
        }
        // Whoever swipes the codes away has not saved them yet.
        .interactiveDismissDisabled(isBusy || recovery != nil)
    }

    @ViewBuilder private var steps: some View {
        Section {
            Button("Open Authenticator App", systemImage: "arrow.up.forward.app") {
                openURL(setup.address) { isOpen in
                    if !isOpen { problem = "There is no authenticator app on this device." }
                }
            }
            Button(hasCopied ? "Copied" : "Copy Key", systemImage: hasCopied ? "checkmark" : "doc.on.doc") {
                // Not to other devices, and not for long.
                UIPasteboard.general.setItems(
                    [[UIPasteboard.typeAutomatic: setup.secret]],
                    options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(600)])
                hasCopied = true
            }
        } footer: {
            Text("Add toban to your authenticator app, like Apple's Passwords. If it does not open, copy the key into it.")
        }
        Section {
            CodeField(code: $code, send: confirm)
        } footer: {
            if let problem {
                Text(problem).foregroundStyle(.red)
            } else {
                Text("Then enter the code it shows.")
            }
        }
    }

    @ViewBuilder private func codes(_ codes: [String]) -> some View {
        Section {
            ForEach(codes, id: \.self) { Text(verbatim: $0).monospaced().textSelection(.enabled) }
        } footer: {
            Text(
                "If you lose your authenticator app, you can sign in with one of these instead. Each works once. Save them now, they will not be shown again."
            )
        }
        Section {
            ShareLink("Save or Share", item: codes.joined(separator: "\n"))
        }
    }

    private func confirm() {
        guard !code.isBlank, !isBusy else { return }
        isBusy = true
        problem = nil
        Task {
            do {
                let codes = try await session.confirmCodes(code)
                withAnimation { recovery = codes }
            } catch {
                problem = SignInProblem(error).text
                code = ""
            }
            isBusy = false
        }
    }
}
