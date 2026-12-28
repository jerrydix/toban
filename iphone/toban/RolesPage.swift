import SwiftUI
import TobanKit

/// All roles of the apartment. Every change is saved right away.
struct RolesPage: View {
    @Environment(Household.self) private var home
    @State private var isAdding = false
    @State private var deleting: Role?
    @State private var problem: Problem?

    var body: some View {
        List {
            ForEach(home.roles, id: \.name) { role in
                NavigationLink {
                    RolePage(name: role.name)
                } label: {
                    HStack {
                        ItemLabel(name: role.name, symbol: role.symbol)
                        Spacer()
                        Text(role.chores.count, format: .number).foregroundStyle(.secondary)
                    }
                }
                .swipeActions {
                    // Not destructive yet: iOS would take the row away before
                    // the question is answered.
                    Button("Delete", systemImage: "trash") { deleting = role }.tint(.red)
                }
            }
            .onMove { from, to in
                let names = home.roles.map(\.name)
                change { $0.move(names, from: from, to: to, by: \.name) }
            }
            .listRowBackground(Color.row)
        }
        .tobanList()
        .overlay {
            if home.roles.isEmpty {
                ContentUnavailableView {
                    Label("No roles yet", systemImage: "list.bullet")
                } actions: {
                    Button("Add Role") { isAdding = true }.buttonStyle(.bordered)
                }
            }
        }
        .navigationTitle("Roles and tasks")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Role", systemImage: "plus") { isAdding = true }
            }
        }
        .sheet(isPresented: $isAdding) {
            ItemForm(title: "Add Role", prompt: "Role Name", standIn: "briefcase") { name, icon in
                try await home.changeRoles { roles in
                    guard !roles.contains(where: { $0.name == name }) else { throw NameTaken.role }
                    roles.append(Role(name: name, icon: icon))
                }
            }
        }
        .deletes($deleting) { role in change { $0.removeAll { $0.name == role.name } } }
        .alert($problem)
    }

    private func change(_ change: @escaping (inout [Role]) -> Void) {
        Task {
            do { try await home.changeRoles(change) } catch { problem = .notSaved }
        }
    }
}

/// One role and its chores.
private struct RolePage: View {
    @Environment(Household.self) private var home
    @Environment(\.dismiss) private var dismiss
    @State var name: String
    @State private var isAdding = false
    @State private var isEditing = false
    @State private var editing: Chore?
    @State private var deleting: Role?
    @State private var problem: Problem?

    private var role: Role? { home.roles.first { $0.name == name } }

    var body: some View {
        List {
            ForEach(role?.chores ?? [], id: \.name) { chore in
                Button { editing = chore } label: {
                    ItemLabel(name: chore.name, symbol: chore.symbol)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .foregroundStyle(.primary)
            }
            .onDelete { places in
                let gone = places.map { role!.chores[$0].name }
                change { $0.chores.removeAll { gone.contains($0.name) } }
            }
            .onMove { from, to in
                let names = role!.chores.map(\.name)
                change { $0.chores.move(names, from: from, to: to, by: \.name) }
            }
            .listRowBackground(Color.row)
        }
        .tobanList()
        .overlay {
            if role?.chores.isEmpty ?? false {
                ContentUnavailableView {
                    Label("No chores for this role", systemImage: "checklist")
                } actions: {
                    Button("Add Chore") { isAdding = true }.buttonStyle(.bordered)
                }
            }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Add Chore", systemImage: "plus") { isAdding = true }
                Menu("More", systemImage: "ellipsis") {
                    Button("Edit Role", systemImage: "pencil") { isEditing = true }
                    Button("Delete Role", systemImage: "trash", role: .destructive) { deleting = role }
                }
            }
        }
        .sheet(isPresented: $isAdding) {
            ItemForm(title: "Add Chore", prompt: "Chore Name", standIn: Icon.chore.symbol) { chore, icon in
                try await save { role in
                    guard !role.chores.contains(where: { $0.name == chore }) else { throw NameTaken.chore }
                    role.chores.append(Chore(name: chore, icon: icon))
                }
            }
        }
        .sheet(item: $editing) { old in
            ItemForm(
                title: "Edit Chore", prompt: "Chore Name", standIn: Icon.chore.symbol, name: old.name, icon: old.icon
            ) { chore, icon in
                try await save { role in
                    guard chore == old.name || !role.chores.contains(where: { $0.name == chore })
                    else { throw NameTaken.chore }
                    guard let place = role.chores.firstIndex(where: { $0.name == old.name }) else { return }
                    role.chores[place].name = chore
                    role.chores[place].icon = icon
                }
            }
        }
        .sheet(isPresented: $isEditing) {
            ItemForm(
                title: "Edit Role", prompt: "Role Name", standIn: "briefcase", name: name, icon: role?.icon
            ) { new, icon in
                let old = name
                do {
                    try await home.changeRoles { roles in
                        guard new == old || !roles.contains(where: { $0.name == new }) else { throw NameTaken.role }
                        guard let place = roles.firstIndex(where: { $0.name == old }) else { return }
                        roles[place].name = new
                        roles[place].icon = icon
                        // This page goes on with the new name.
                        name = new
                    }
                } catch {
                    name = old
                    throw error
                }
            }
        }
        .deletes($deleting) { _ in
            Task {
                do {
                    try await home.changeRoles { $0.removeAll { $0.name == name } }
                } catch {
                    problem = .notSaved
                }
            }
        }
        .alert($problem)
        // Somebody else may delete it. While the user gives it a new name, it is
        // only gone for a moment.
        .onChange(of: role == nil && !isEditing) { _, isGone in if isGone { dismiss() } }
    }

    private func save(_ change: @escaping (inout Role) throws -> Void) async throws {
        try await home.changeRoles { [name] roles in
            guard let place = roles.firstIndex(where: { $0.name == name }) else { return }
            try change(&roles[place])
        }
    }

    private func change(_ change: @escaping (inout Role) -> Void) {
        Task {
            do { try await save(change) } catch { problem = .notSaved }
        }
    }
}

extension Chore: @retroactive Identifiable {
    public var id: String { name }
}

extension View {
    /// Asks before a role goes, as its chores go with it.
    fileprivate func deletes(_ role: Binding<Role?>, delete: @escaping (Role) -> Void) -> some View {
        alert(
            "Delete \"\(role.wrappedValue?.name ?? "")\"?",
            isPresented: Binding { role.wrappedValue != nil } set: { if !$0 { role.wrappedValue = nil } },
            presenting: role.wrappedValue
        ) { role in
            Button("Delete", role: .destructive) { delete(role) }
            Button("Cancel", role: .cancel) {}
        } message: { role in
            if !role.chores.isEmpty { Text("This will also delete all chores in this role.") }
        }
    }
}

extension Array {
    /// Moves what the user has moved on the screen, where the order was
    /// `names`. On the server it may be a different one by now.
    fileprivate mutating func move(
        _ names: [String], from: IndexSet, to: Int, by name: KeyPath<Element, String>
    ) {
        var order = names
        order.move(fromOffsets: from, toOffset: to)
        // What was added in the meantime stays at the end.
        sort { a, b in
            (order.firstIndex(of: a[keyPath: name]) ?? .max) < (order.firstIndex(of: b[keyPath: name]) ?? .max)
        }
    }
}

// MARK: - The form for a role or a chore

private enum NameTaken: Error { case role, chore }

private struct ItemForm: View {
    @Environment(\.dismiss) private var dismiss
    let title: LocalizedStringKey
    let prompt: LocalizedStringKey

    /// The symbol without a chosen icon.
    let standIn: String
    @State var name = ""
    @State var icon: Int?
    let save: (String, Int?) async throws -> Void

    @State private var isSaving = false
    @State private var problem: Problem?
    @FocusState private var isTyping: Bool
    @ScaledMetric private var cell = 46

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 16) {
                        Image(systemName: Icon.stored(icon)?.symbol ?? standIn)
                            .font(.system(size: 38, weight: .medium))
                            .foregroundStyle(.onAccent)
                            .frame(width: 84, height: 84)
                            .background(.tint, in: .circle)
                            .contentTransition(.symbolEffect(.replace))
                            .accessibilityHidden(true)
                        TextField(prompt, text: $name)
                            .font(.title3.weight(.semibold))
                            .multilineTextAlignment(.center)
                            .focused($isTyping)
                            .submitLabel(.done)
                            .padding(12)
                            .background(.page, in: .rect(cornerRadius: 14, style: .continuous))
                    }
                    .padding(.vertical, 8)
                } footer: {
                    if let problem { ProblemText(problem) }
                }
                .listRowBackground(Color.row)
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: cell))], spacing: 10) {
                        ForEach(Icon.all) { option in
                            Button {
                                withAnimation(.snappy) { icon = option.id }
                            } label: {
                                Image(systemName: option.symbol)
                                    .foregroundStyle(icon == option.id ? Color.onAccent : .primary)
                                    .frame(width: cell, height: cell)
                                    .background(
                                        icon == option.id ? Color.accentColor : .primary.opacity(0.07), in: .circle)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(verbatim: option.name))
                            .accessibilityAddTraits(icon == option.id ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(Color.row)
            }
            .tobanList()
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                SheetButtons(isSaving: isSaving, canSave: !name.isBlank, save: submit)
            }
            .onChange(of: name) { problem = nil }
            // Whoever edits may only want another icon.
            .onAppear { isTyping = name.isEmpty }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private func submit() {
        isSaving = true
        Task {
            do {
                try await save(name.trimmed, icon)
                dismiss()
            } catch NameTaken.role {
                problem = Problem(title: "A role with this name already exists.")
            } catch NameTaken.chore {
                problem = Problem(title: "This chore already exists in this role.")
            } catch {
                problem = .notSaved
            }
            isSaving = false
        }
    }
}
