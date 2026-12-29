import SwiftUI
import TobanKit

/// For somebody who does not live anywhere yet: join a shared apartment with a
/// code, or create one.
struct ApartmentsPage: View {
    @Environment(Session.self) private var session
    /// As much of it as there is in the boxes.
    @State private var code = ""
    /// Where the code leads, for as long as the user has not decided.
    @State private var found: Found?
    /// A code to go on with once no sheet is open any more.
    @State private var next: String?
    @State private var isScanning = false
    @State private var isCreating = false
    @State private var isLeaving = false
    @State private var isBusy = false
    @State private var problem: Problem?

    private struct Found { let name: String, code: String }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InviteCodeField(code: $code, submit: lookUp)
                        // Far enough in for the round corners of the row not to cut it.
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                        .listRowBackground(Color.clear)
                } header: {
                    Text("Invite Code")
                } footer: {
                    if let problem {
                        ProblemText(problem)
                    } else {
                        Text(
                            "You need a code from somebody who lives there. They find it in their settings, under “Invite Flatmates”."
                        )
                    }
                }
                if ScanPage.isSupported {
                    Section {
                        Button("Scan QR Code", systemImage: "qrcode.viewfinder") { isScanning = true }
                    }
                    .listRowBackground(Color.row)
                }
                Section {
                    Button("Create new shared apartment", systemImage: "plus") { isCreating = true }
                }
                .listRowBackground(Color.row)
            }
            .tobanList()
            .disabled(isBusy)
            .onChange(of: code) { problem = nil }
            .navigationTitle("Shared Apartment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Logout") { isLeaving = true }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isBusy {
                        ProgressView()
                    } else {
                        Button("Join", action: lookUp).disabled(code.count < Invite.codeLength)
                    }
                }
            }
        }
        .sheet(isPresented: $isCreating, onDismiss: goOn) { NewApartmentPage().environment(session) }
        .sheet(isPresented: $isScanning, onDismiss: goOn) { ScanPage { next = $0 } }
        .onChange(of: session.openedInvite, initial: true) {
            guard let invite = session.openedInvite else { return }
            session.openedInvite = nil
            next = invite
            if isCreating || isScanning {
                isCreating = false
                isScanning = false
            } else {
                goOn()
            }
        }
        .alert("Logout from toban?", isPresented: $isLeaving) {
            Button("Logout", role: .destructive) { session.signOut() }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Join \"\(found?.name ?? "")\"?",
            isPresented: Binding { found != nil } set: { if !$0 { found = nil } }, presenting: found
        ) { found in
            Button("Join") { join(found) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func goOn() {
        guard let next else { return }
        self.next = nil
        code = Invite.entered(next)
        // The new code takes away the old problem first.
        Task { lookUp() }
    }

    /// Says where the code leads before anything happens.
    private func lookUp() {
        guard code.count == Invite.codeLength else { return }
        run { found = Found(name: try await session.apartment(for: code), code: code) }
    }

    /// On success the app shows the apartment instead of this page.
    private func join(_ found: Found) {
        run { try await session.join(with: found.code) }
    }

    private func run(_ action: @escaping () async throws -> Void) {
        guard !isBusy else { return }
        isBusy = true
        problem = nil
        Task {
            do { try await action() } catch { problem = Problem(error) }
            isBusy = false
        }
    }
}

private struct NewApartmentPage: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Session.self) private var session
    @State private var name = ""
    @State private var usesTemplate = true
    @State private var isSaving = false
    @State private var problem: Problem?
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .focused($isTyping)
                        .submitLabel(.done)
                        .onSubmit(create)
                } footer: {
                    if let problem { ProblemText(problem) }
                }
                .listRowBackground(Color.row)
                Toggle("Use chores template", isOn: $usesTemplate)
                    .listRowBackground(Color.row)
            }
            .tobanList()
            .navigationTitle("New apartment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetButtons(isSaving: isSaving, canSave: !name.isBlank, save: create)
            }
            .onAppear { isTyping = true }
            .onChange(of: name) { problem = nil }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func create() {
        guard !name.isBlank, !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await session.createApartment(name: name.trimmed, roles: usesTemplate ? Template.roles : [])
                dismiss()
            } catch {
                problem = Problem(error)
            }
            isSaving = false
        }
    }
}

// MARK: - For all pages where something is entered

/// Cancel and save, where iOS has them on a sheet.
struct SheetButtons: ToolbarContent {
    @Environment(\.dismiss) private var dismiss
    let isSaving: Bool
    let canSave: Bool
    var action: LocalizedStringKey = "Save"
    let save: () -> Void

    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Cancel", role: .cancel) { dismiss() }.disabled(isSaving)
        }
        ToolbarItem(placement: .confirmationAction) {
            if isSaving {
                ProgressView()
            } else {
                Button(action, action: save).disabled(!canSave)
            }
        }
    }
}

struct ProblemText: View {
    let problem: Problem

    init(_ problem: Problem) {
        self.problem = problem
    }

    var body: some View {
        VStack(alignment: .leading) {
            Text(problem.title)
            if let message = problem.message { Text(message) }
        }
        .foregroundStyle(.red)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var isBlank: Bool { trimmed.isEmpty }
}
