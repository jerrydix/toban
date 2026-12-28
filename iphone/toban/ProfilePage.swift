import AuthenticationServices
import PhotosUI
import SwiftUI
import TobanKit

/// The user's own account: their picture, their name and how they sign in.
struct ProfilePage: View {
    @Environment(Session.self) private var session
    @Environment(\.webAuthenticationSession) private var browser
    @State private var isChoosing = false
    @State private var chosen: PhotosPickerItem?
    @State private var isSavingPicture = false
    @State private var isRenaming = false
    @State private var isChangingPassword = false
    @State private var providers: [Provider] = []
    @State private var linked: Set<String> = []
    /// The provider that is being linked or unlinked.
    @State private var busy: Provider?
    @State private var unlinking: Provider?
    /// Nil until the server has answered.
    @State private var passkeys: [Passkey]?
    @State private var isChangingPasskeys = false
    @State private var removing: Passkey?
    @State private var setup: CodeSetup?
    @State private var isStartingCodes = false
    @State private var isStoppingCodes = false
    @State private var problem: Problem?

    var body: some View {
        Form {
            Section { picture.listRowBackground(Color.clear) }
            Group {
                account
                codes
                if let passkeys { list(passkeys) }
                if !providers.isEmpty { links }
            }
            .listRowBackground(Color.row)
        }
        .tobanList()
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .photosPicker(isPresented: $isChoosing, selection: $chosen, matching: .images)
        .onChange(of: chosen) { if let chosen { use(chosen) } }
        .task { await loadLinks() }
        // Handed over directly, like the settings themselves.
        .sheet(isPresented: $isRenaming) { NamePage(session: session) }
        .sheet(isPresented: $isChangingPassword) { PasswordPage(session: session) }
        .sheet(isPresented: Binding { setup != nil } set: { if !$0 { setup = nil } }) {
            if let setup { CodeSetupPage(session: session, setup: setup) }
        }
        .sheet(isPresented: $isStoppingCodes) {
            CodePage(title: "Turn Off Codes?", action: "Turn Off") { try await session.stopCodes($0) }
        }
        .alert(
            "Remove this passkey?",
            isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } }, presenting: removing
        ) { passkey in
            Button("Remove", role: .destructive) { changePasskeys { try await session.remove(passkey) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("You can then no longer sign in with it. Delete it in your Passwords app as well.")
        }
        .alert(
            "Unlink \(unlinking?.name ?? "")?",
            isPresented: Binding { unlinking != nil } set: { if !$0 { unlinking = nil } }, presenting: unlinking
        ) { provider in
            Button("Unlink", role: .destructive) { change(provider) { try await session.unlink(provider) } }
            Button("Cancel", role: .cancel) {}
        } message: { provider in
            Text("You can then no longer sign in to this account with \(provider.name).")
        }
        .alert($problem)
    }

    // MARK: Picture

    private var picture: some View {
        Group {
            if session.picture == nil {
                Button { isChoosing = true } label: { pictureLabel("Add Photo") }
            } else {
                Menu {
                    Button("Choose Photo", systemImage: "photo") { isChoosing = true }
                    Button("Remove Photo", systemImage: "trash", role: .destructive) { save(nil) }
                } label: {
                    pictureLabel("Edit")
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isSavingPicture)
        .frame(maxWidth: .infinity)
        .animation(.default, value: session.picture)
    }

    /// The picture is part of the button: that is where people tap first.
    private func pictureLabel(_ action: LocalizedStringKey) -> some View {
        VStack(spacing: 12) {
            ProfilePicture(size: 112)
                .overlay {
                    if isSavingPicture {
                        ProgressView().frame(width: 112, height: 112).background(.ultraThinMaterial, in: .circle)
                    }
                }
            Text(action)
                .foregroundStyle(.tint)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background(.row, in: .capsule)
        }
        .contentShape(.rect)
    }

    private func use(_ item: PhotosPickerItem) {
        chosen = nil
        isSavingPicture = true
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self),
                let jpeg = await Task.detached(operation: { data.squareJPEG }).value
            else {
                problem = Problem(title: "This picture cannot be used.")
                isSavingPicture = false
                return
            }
            save(jpeg)
        }
    }

    private func save(_ jpeg: Data?) {
        isSavingPicture = true
        Task {
            do { try await session.setPicture(jpeg) } catch { problem = .notSaved }
            isSavingPicture = false
        }
    }

    // MARK: Name and password

    private var account: some View {
        Section {
            Button { isRenaming = true } label: {
                LabeledContent("Name") {
                    HStack(spacing: 6) {
                        Text(session.account?.name ?? "")
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .imageScale(.small)
                            .accessibilityHidden(true)
                    }
                }
            }
            .tint(.primary)
            LabeledContent("Email", value: session.account?.email ?? "")
            if session.account?.hasPassword == true {
                Button("Change Password") { isChangingPassword = true }
            }
        }
    }

    // MARK: Codes and passkeys

    private var codes: some View {
        Section {
            if session.account?.hasCodes == true {
                LabeledContent("Two-Factor Codes", value: String(localized: "On"))
                Button("Turn Off…") { isStoppingCodes = true }
            } else {
                Button("Set Up Two-Factor Codes") { startCodes() }.disabled(isStartingCodes)
            }
        } footer: {
            Text("When you sign in, also ask for a code from an authenticator app.")
        }
    }

    private func startCodes() {
        isStartingCodes = true
        Task {
            do { setup = try await session.startCodes() } catch { problem = Problem(title: SignInProblem(error).text) }
            isStartingCodes = false
        }
    }

    private func list(_ passkeys: [Passkey]) -> some View {
        Section {
            ForEach(passkeys) { passkey in
                HStack(spacing: 12) {
                    Image.passkey.resizable().scaledToFit().frame(width: 22, height: 22).accessibilityHidden(true)
                    VStack(alignment: .leading) {
                        if passkey.name.isEmpty { Text("Passkey") } else { Text(verbatim: passkey.name) }
                        Text("Added on \(passkey.created.formatted(date: .abbreviated, time: .omitted))")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if hasOtherWay {
                        // Grey, as the accent colour is red already.
                        Button("Remove") { removing = passkey }.tint(.secondary)
                    }
                }
                .buttonStyle(.borderless)
            }
            Button("Add Passkey") {
                changePasskeys { try await session.addPasskey { try await browser.visit($0) } }
            }
        } header: {
            Text("Passkeys")
        } footer: {
            Text("Sign in with Face ID, Touch ID or your passcode instead of a password.")
        }
        .disabled(isChangingPasskeys)
    }

    /// Whether they can still sign in if one of the passkeys or links goes.
    private var hasOtherWay: Bool {
        session.account?.hasPassword == true
            || providers.count { linked.contains($0.id) } + (passkeys?.count ?? 0) > 1
    }

    private func changePasskeys(_ work: @escaping () async throws -> Void) {
        isChangingPasskeys = true
        Task {
            do {
                try await work()
                let now = try await session.passkeys()
                withAnimation { passkeys = now }
            } catch where isCancelled(error) {
            } catch {
                problem = Problem(title: SignInProblem(error).text)
            }
            isChangingPasskeys = false
        }
    }

    // MARK: Linked accounts

    private var links: some View {
        Section("Linked accounts") {
            ForEach(providers) { provider in
                HStack(spacing: 12) {
                    provider.icon.resizable().scaledToFit().frame(width: 22, height: 22).accessibilityHidden(true)
                    Text(verbatim: provider.name)
                    Spacer()
                    if busy == provider {
                        ProgressView()
                    } else if !linked.contains(provider.id) {
                        Button("Link") { link(provider) }.accessibilityLabel("Link \(provider.name)")
                    } else if !hasOtherWay {
                        Text("Linked").foregroundStyle(.secondary)
                    } else {
                        // Grey, as the accent colour is red already.
                        Button("Unlink") { unlinking = provider }
                            .tint(.secondary)
                            .accessibilityLabel("Unlink \(provider.name)")
                    }
                }
                // Otherwise the whole row is the button.
                .buttonStyle(.borderless)
                .disabled(busy != nil)
            }
        }
    }

    private func loadLinks() async {
        // The page is complete without them, so nobody is told if it fails.
        while !Task.isCancelled {
            if let all = try? await session.providers(), let mine = try? await session.linkedProviders(),
                let keys = try? await session.passkeys()
            {
                linked = mine
                withAnimation { (providers, passkeys) = (all, keys) }
                return
            }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    private func link(_ provider: Provider) {
        change(provider) {
            try await session.signIn(with: provider) { try await browser.visit($0) }
        }
    }

    private func change(_ provider: Provider, _ work: @escaping () async throws -> Void) {
        busy = provider
        Task {
            do {
                try await work()
                linked = try await session.linkedProviders()
            } catch where isCancelled(error) {
            } catch {
                problem = Problem(title: SignInProblem(error).text)
            }
            busy = nil
        }
    }
}

// MARK: - The picture

/// The user's picture in a circle, or their initials.
struct ProfilePicture: View {
    @Environment(Session.self) private var session
    let size: CGFloat

    var body: some View {
        Group {
            if let picture = session.picture.flatMap(UIImage.init) {
                Image(uiImage: picture).resizable().scaledToFill()
            } else {
                Text(verbatim: initials)
                    .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.onAccent)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.accentColor)
            }
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
        .accessibilityHidden(true)
    }

    /// Of the first and the last name.
    private var initials: String {
        let names = (session.account?.name ?? "").split(separator: " ")
        return [names.first, names.dropFirst().last].compactMap { $0?.first?.uppercased() }.joined()
    }
}

extension Data {
    /// The middle of a picture as a small square: the right way up, and without
    /// what else is in the file, like where it was taken.
    nonisolated fileprivate var squareJPEG: Data? {
        let side = 512.0
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side * 4,
        ]
        guard let file = CGImageSourceCreateWithData(self as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(file, 0, options as CFDictionary)
        else { return nil }
        let scale = side / Double(Swift.min(image.width, image.height))
        let size = CGSize(width: Double(image.width) * scale, height: Double(image.height) * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format)
            .jpegData(withCompressionQuality: 0.8) { context in
                UIColor.white.setFill()
                context.fill(context.format.bounds)
                UIImage(cgImage: image).draw(
                    in: CGRect(
                        origin: CGPoint(x: (side - size.width) / 2, y: (side - size.height) / 2), size: size))
            }
    }
}

// MARK: - The sheets

private struct NamePage: View {
    @Environment(\.dismiss) private var dismiss
    let session: Session
    @State private var name: String
    @State private var isSaving = false
    @State private var problem: Problem?
    @FocusState private var isTyping: Bool

    init(session: Session) {
        self.session = session
        _name = State(initialValue: session.account?.name ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .textContentType(.nickname)
                        .focused($isTyping)
                        .submitLabel(.done)
                        .onSubmit(save)
                } footer: {
                    if let problem { ProblemText(problem) }
                }
                .listRowBackground(Color.row)
            }
            .tobanList()
            .navigationTitle("Name")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetButtons(isSaving: isSaving, canSave: !name.isBlank, save: save) }
            .onAppear { isTyping = true }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(isSaving)
    }

    private func save() {
        guard !name.isBlank, !isSaving else { return }
        isSaving = true
        Task {
            do {
                try await session.rename(to: name.trimmed)
                dismiss()
            } catch {
                problem = .notSaved
            }
            isSaving = false
        }
    }
}

private struct PasswordPage: View {
    @Environment(\.dismiss) private var dismiss
    let session: Session
    @State private var old = ""
    @State private var new = ""
    @State private var repeated = ""
    @State private var isSaving = false
    @State private var problem: LocalizedStringKey?
    @FocusState private var field: Field?

    private enum Field { case old, new, repeated }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        // So that iOS saves the new password for the right account.
                        TextField("Email", text: .constant(session.account?.email ?? ""))
                            .textContentType(.username)
                            .foregroundStyle(.secondary)
                            .disabled(true)
                        SecureField("Current password", text: $old)
                            .asPassword(.password)
                            .focused($field, equals: .old)
                            .submitLabel(.next)
                            .onSubmit { field = .new }
                    }
                    Section {
                        SecureField("New password", text: $new)
                            .asPassword(.newPassword)
                            .focused($field, equals: .new)
                            .submitLabel(.next)
                            .onSubmit { field = .repeated }
                        SecureField("Repeat new password", text: $repeated)
                            .asPassword(.newPassword)
                            .focused($field, equals: .repeated)
                            .submitLabel(.done)
                            .onSubmit(save)
                    } footer: {
                        if let problem {
                            Text(problem).foregroundStyle(.red)
                        } else {
                            Text("You will be signed out on your other devices.")
                        }
                    }
                }
                .listRowBackground(Color.row)
            }
            .tobanList()
            .navigationTitle("Change Password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetButtons(isSaving: isSaving, canSave: canSave, save: save) }
            .onAppear { field = .old }
        }
        .interactiveDismissDisabled(isSaving)
    }

    private var canSave: Bool { ![old, new, repeated].contains("") }

    private func save() {
        guard canSave, !isSaving else { return }
        guard new == repeated else { return problem = "The passwords do not match." }
        isSaving = true
        problem = nil
        Task {
            do {
                try await session.changePassword(from: old, to: new)
                dismiss()
            } catch {
                problem = SignInProblem(error).text
            }
            isSaving = false
        }
    }
}
