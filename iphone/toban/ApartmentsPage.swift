import SwiftUI
import TobanKit

/// For somebody who does not live anywhere yet: join a shared apartment, or
/// create one.
struct ApartmentsPage: View {
    @Environment(Session.self) private var session
    @State private var apartments: Apartments
    @State private var chosen: Apartment?
    @State private var isCreating = false
    @State private var isLeaving = false
    @State private var isJoining = false
    @State private var problem: Problem?

    init(session: Session) {
        _apartments = State(initialValue: Apartments(session: session))
    }

    var body: some View {
        NavigationStack {
            List(apartments.all ?? []) { apartment in
                Button { chosen = apartment } label: { row(apartment) }
                    .disabled(apartment.isFull)
                    // Not in the colour of the app: all of them are buttons.
                    .tint(.primary)
                    .listRowBackground(Color.row)
            }
            .tobanList()
            .overlay { placeholder }
            .disabled(isJoining)
            .refreshable { await apartments.reload() }
            .navigationTitle("Select shared apartment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Logout") { isLeaving = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Create new shared apartment", systemImage: "plus") { isCreating = true }
                }
            }
        }
        .task { await apartments.follow() }
        .sheet(isPresented: $isCreating) { NewApartmentPage(apartments: apartments) }
        .alert("Logout from toban?", isPresented: $isLeaving) {
            Button("Logout", role: .destructive) { session.signOut() }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Join \"\(chosen?.name ?? "")\"?",
            isPresented: Binding { chosen != nil } set: { if !$0 { chosen = nil } }, presenting: chosen
        ) { apartment in
            Button("Join") { join(apartment) }
            Button("Cancel", role: .cancel) {}
        }
        .alert($problem)
    }

    private func row(_ apartment: Apartment) -> some View {
        HStack {
            Text(apartment.name)
            Spacer()
            HStack(spacing: 6) {
                Image(systemName: "person.2").accessibilityHidden(true)
                Text(verbatim: "\(apartment.count)/\(apartment.maxMembers)").monospacedDigit()
            }
            .foregroundStyle(.secondary)
        }
        .contentShape(.rect)
    }

    @ViewBuilder private var placeholder: some View {
        if let all = apartments.all {
            if all.isEmpty {
                ContentUnavailableView {
                    Label("No shared apartments yet", systemImage: "house")
                } actions: {
                    Button("Create new shared apartment") { isCreating = true }
                        .buttonStyle(.borderedProminent)
                }
            }
        } else if let error = apartments.problem {
            FailedView(error: error) { await apartments.reload() }
        } else {
            ProgressView()
        }
    }

    private func join(_ apartment: Apartment) {
        isJoining = true
        Task {
            // On success the app shows the apartment instead of this page.
            do { try await apartments.join(apartment) } catch { problem = Problem(error) }
            isJoining = false
        }
    }
}

private struct NewApartmentPage: View {
    @Environment(\.dismiss) private var dismiss
    let apartments: Apartments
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
                try await apartments.create(name: name.trimmed, roles: usesTemplate ? Template.roles : [])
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
