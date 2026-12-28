import SwiftUI
import TobanKit

struct SettingsPage: View {
    @Environment(Session.self) private var session
    @Environment(Household.self) private var home
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage(Appearance.key) private var appearance = Appearance.system
    @AppStorage(Reminders.isOnKey) private var remindersAreOn = false
    @AppStorage(Reminders.planKey) private var reminderPlan = Reminders.Plan.monday
    @State private var isSigningOut = false
    @State private var isLeaving = false
    @State private var isNotAllowed = false
    @State private var isBusy = false
    @State private var problem: Problem?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    profile
                    you
                    apartment
                    about
                    Section {
                        Button("Leave shared apartment", role: .destructive) { isLeaving = true }
                        Button("Logout", role: .destructive) { isSigningOut = true }
                    }
                }
                .listRowBackground(Color.row)
            }
            .tobanList()
            .disabled(isBusy)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        // A sheet does not take it over from the page below.
        .preferredColorScheme(appearance.scheme)
        .alert("Logout from toban?", isPresented: $isSigningOut) {
            Button("Logout", role: .destructive) { session.signOut() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Are you sure you want to leave the shared apartment?", isPresented: $isLeaving) {
            Button("Leave shared apartment", role: .destructive, action: leave)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Notifications are switched off for toban.", isPresented: $isNotAllowed) {
            Button("Open Settings") { open(UIApplication.openNotificationSettingsURLString) }
            Button("Cancel", role: .cancel) {}
        }
        .alert($problem)
    }

    // MARK: Sections

    private var profile: some View {
        Section {
            NavigationLink {
                ProfilePage()
            } label: {
                HStack(spacing: 14) {
                    ProfilePicture(size: 58)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(session.account?.name ?? "").font(.title3.weight(.medium))
                        Text(session.account?.email ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .truncationMode(.middle)
                    }
                    .lineLimit(1)
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var you: some View {
        Section {
            Toggle(isOn: saving(home.isActive) { try await home.setActive($0) }) {
                Label("Available to work", systemImage: "figure.walk")
            }
            Toggle(isOn: Binding { remindersAreOn } set: { switchReminders($0) }) {
                Label("Notifications", systemImage: "bell")
            }
            if remindersAreOn {
                Picker(selection: $reminderPlan) {
                    ForEach(Reminders.Plan.allCases, id: \.self) { Text($0.name) }
                } label: {
                    Label("Schedule", systemImage: "calendar.badge.clock")
                }
                .onChange(of: reminderPlan) { schedule() }
            }
            Picker(selection: $appearance) {
                ForEach(Appearance.allCases, id: \.self) { Text($0.name) }
            } label: {
                Label("Appearance", systemImage: "circle.lefthalf.filled")
            }
            // iOS has a page for this, for each app.
            Button { open(UIApplication.openSettingsURLString) } label: {
                LabeledContent {
                    HStack(spacing: 6) {
                        Text(language)
                        Image(systemName: "arrow.up.forward").font(.footnote.weight(.semibold))
                    }
                } label: {
                    Label {
                        Text("Language")
                    } icon: {
                        Image(systemName: "globe").foregroundStyle(Color.accentColor)
                    }
                }
            }
            // Looks like the other rows, although it is a button.
            .tint(.primary)
        }
    }

    @ViewBuilder private var apartment: some View {
        Section(home.name) {
            NavigationLink {
                RolesPage()
            } label: {
                Label("Roles and tasks", systemImage: "list.bullet")
            }
        }
        Section("Role Assignment") {
            Picker("Role Assignment", selection: saving(home.algorithm) { try await home.use($0) }) {
                ForEach(Algorithm.allCases, id: \.self) { algorithm in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(algorithm.name)
                        Text(algorithm.explanation).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    private var about: some View {
        Section("About") {
            LabeledContent("Version", value: version)
            LabeledContent("Developer") { Text(verbatim: "Jeremy Dix") }
            Link(destination: URL(string: "https://github.com/jerrydix")!) { Text(verbatim: "GitHub") }
            Link(destination: URL(string: "https://chernogop.itch.io/")!) { Text(verbatim: "Itch.io") }
            Link(destination: URL(string: "https://www.linkedin.com/in/jeremy-dix-805215235/")!) {
                Text(verbatim: "LinkedIn")
            }
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private var language: String {
        let code = Bundle.main.preferredLocalizations[0]
        return Locale(identifier: code).localizedString(forIdentifier: code) ?? code
    }

    // MARK: Changes

    /// Shows `value`, and sends what the user chooses instead to the server.
    private func saving<Value: Sendable>(
        _ value: Value, _ save: @escaping (Value) async throws -> Void
    ) -> Binding<Value> {
        Binding {
            value
        } set: { new in
            Task {
                do { try await save(new) } catch { problem = .notSaved }
            }
        }
    }

    private func switchReminders(_ isOn: Bool) {
        remindersAreOn = isOn
        Task {
            if isOn, await !Reminders.isAllowed() {
                remindersAreOn = false
                isNotAllowed = true
            }
            schedule()
        }
    }

    private func schedule() {
        Task { await Reminders.schedule(isActive: home.isActive) }
    }

    private func leave() {
        isBusy = true
        Task {
            // On success the list of apartments replaces everything.
            do { try await home.leave() } catch { problem = Problem(error) }
            isBusy = false
        }
    }

    private func open(_ address: String) {
        openURL(URL(string: address)!)
    }
}

extension Algorithm {
    fileprivate var name: LocalizedStringKey {
        switch self {
        case .rotating: "Weekly rotation"
        case .fixed: "Always static"
        case .random: "Random (fair)"
        }
    }

    fileprivate var explanation: LocalizedStringKey {
        switch self {
        case .rotating: "Roles rotate each week so everyone takes turns"
        case .fixed: "Same roles assigned to the same people every week"
        case .random: "Randomly shuffled each week, balanced over time"
        }
    }
}
