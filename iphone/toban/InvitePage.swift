import CoreImage.CIFilterBuiltins
import SwiftUI
import TobanKit

/// Shows the code that lets others move in with the user.
struct InvitePage: View {
    @Environment(Session.self) private var session
    @State private var invite: Invite?
    /// Why there is no code to show.
    @State private var failure: (any Error)?
    @State private var hasCopied = false
    @State private var isRenewing = false
    @State private var problem: Problem?

    var body: some View {
        Form {
            if let invite {
                Group { content(invite) }.listRowBackground(Color.row)
            }
        }
        .tobanList()
        .overlay { if invite == nil { placeholder } }
        .navigationTitle("Invite Flatmates")
        .navigationBarTitleDisplayMode(.inline)
        .task { if invite == nil { await load() } }
        .alert("Make a New Code?", isPresented: $isRenewing) {
            Button("New Code", role: .destructive) { Task { await renew() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The old code and its link then stop working.")
        }
        .alert($problem)
    }

    @ViewBuilder private func content(_ invite: Invite) -> some View {
        Section {
            VStack(spacing: 16) {
                QRCode(text: invite.link.absoluteString).frame(maxWidth: 240)
                HStack(spacing: 0) {
                    Text(verbatim: Invite.readable(invite.code))
                        .font(.title2.monospaced().weight(.semibold))
                        .textSelection(.enabled)
                    copyButton(invite)
                }
                // As wide as the button, so that the code is in the middle.
                .padding(.leading, 44)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        } footer: {
            Text(
                "Let your flatmates scan this with the camera of their phone, or send them the link. It is valid until \(invite.expires.formatted(date: .long, time: .omitted))."
            )
        }
        Section {
            ShareLink("Share Link", item: invite.link)
            Button("New Code", systemImage: "arrow.clockwise") { isRenewing = true }
        }
    }

    private func copyButton(_ invite: Invite) -> some View {
        Button {
            UIPasteboard.general.string = Invite.readable(invite.code)
            hasCopied = true
        } label: {
            Label(hasCopied ? "Copied" : "Copy Code", systemImage: hasCopied ? "checkmark" : "doc.on.doc")
                .labelStyle(.iconOnly)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        // Or a tap anywhere in the row would do.
        .buttonStyle(.borderless)
    }

    @ViewBuilder private var placeholder: some View {
        switch failure {
        case nil:
            ProgressView()
        case Invite.Refusal.full?:
            ContentUnavailableView(
                "Your shared apartment is full.", systemImage: "person.2.slash",
                description: Text("Nobody else can join."))
        case let error?:
            FailedView(error: error) { await load() }
        }
    }

    private func load() async {
        do {
            invite = try await session.invite()
            failure = nil
        } catch {
            if !Task.isCancelled { failure = error }
        }
    }

    private func renew() async {
        do {
            invite = try await session.invite(renew: true)
            hasCopied = false
        } catch Invite.Refusal.full {
            invite = nil
            failure = Invite.Refusal.full
        } catch {
            problem = Problem(error)
        }
    }
}

/// Black on white in dark mode too, or some cameras would not see it.
private struct QRCode: View {
    let text: String

    var body: some View {
        if let image {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(12)
                .background(.white, in: .rect(cornerRadius: 16, style: .continuous))
                .accessibilityElement()
                .accessibilityLabel("QR code")
                .accessibilityAddTraits(.isImage)
        }
    }

    private var image: CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        return filter.outputImage.flatMap { CIContext().createCGImage($0, from: $0.extent) }
    }
}
