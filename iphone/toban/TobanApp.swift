import SwiftUI
import TobanKit

@main
struct TobanApp: App {
    @State private var session = Session(
        server: Server(url: .server),
        vault: KeychainStorage(service: "toban", name: "session"),
        copy: DefaultsStorage(key: "apartment"),
        picture: DefaultsStorage(key: "picture"))
    @AppStorage(Appearance.key) private var appearance = Appearance.system

    var body: some Scene {
        WindowGroup {
            StartPage()
                .environment(session)
                .preferredColorScheme(appearance.scheme)
        }
    }
}

extension URL {
    fileprivate static var server: URL {
        #if DEBUG
            // For a test server on the Mac: launch with `-server http://…`.
            if let other = UserDefaults.standard.string(forKey: "server") { return URL(string: other)! }
        #endif
        return URL(string: "https://toban.jeremydix.com")!
    }
}

/// Shows the page that fits whoever is signed in. The other pages only sign in,
/// sign out or move, and never have to say where to go next.
private struct StartPage: View {
    @Environment(Session.self) private var session
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let account = session.account {
                if let wgID = account.wgID {
                    HomePages(session: session, wgID: wgID).id(account.id + wgID)
                } else {
                    ApartmentsPage().id(account.id)
                }
            } else {
                SignInPage()
            }
        }
        // The website offers this to somebody who has opened the link of an invite.
        .onOpenURL { session.openedInvite = Invite.code(in: $0.absoluteString) }
        .animation(.default, value: session.account?.id)
        .animation(.default, value: session.account?.wgID)
        .task(id: session.account?.id) {
            await session.renew()
            await session.follow()
        }
        .task(id: session.account?.wgID) {
            // Nothing to remind anybody of without an apartment.
            if session.account?.wgID == nil { await Reminders.schedule(isActive: false) }
        }
        .onChange(of: phase) {
            // iOS cuts connections in the background without saying so. And the
            // app stays there for days, so it may be a new week.
            if phase == .active { session.server.live.refresh() }
        }
    }
}

/// The app for somebody who lives in an apartment.
private struct HomePages: View {
    @Environment(Session.self) private var session
    @State private var home: Household
    @State private var showsSettings = false
    @State private var problem: Problem?

    init(session: Session, wgID: String) {
        _home = State(initialValue: Household(session: session, wgID: wgID))
    }

    var body: some View {
        TabView {
            Tab("Tasks", systemImage: "checklist") {
                page { TasksPage() }
            }
            Tab("Overview", systemImage: "calendar") {
                page { OverviewPage() }
            }
        }
        .onChange(of: session.openedInvite, initial: true) {
            if showsSettings, session.openedInvite != nil { showsSettings = false } else { refuseInvite() }
        }
        .alert($problem)
        .sheet(isPresented: $showsSettings, onDismiss: refuseInvite) {
            // Handed over directly: iOS 27 asks a sheet for its alerts before
            // it passes on the environment, and the app would crash.
            SettingsPage().environment(session).environment(home)
        }
        .environment(home)
        .task { await home.follow() }
        .task(id: home.isActive) { await Reminders.schedule(isActive: home.isActive) }
    }

    /// Nobody can live in two places.
    private func refuseInvite() {
        guard session.openedInvite != nil else { return }
        session.openedInvite = nil
        problem = Problem(
            title: "You already live in a shared apartment.", message: "Leave it first to join another one.")
    }

    @ViewBuilder private var settings: some View {
        let button = Button { showsSettings = true } label: {
            // The bar makes room for text on both sides. Without it, the glass
            // is a circle like that of the other buttons.
            ProfilePicture(size: 36).padding(.horizontal, isGlass ? -12 : 0)
        }
        .accessibilityLabel("Settings")
        if isGlass { button } else { button.buttonStyle(.plain) }
    }

    private var isGlass: Bool {
        if #available(iOS 26, *) { true } else { false }
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack {
            Group {
                switch home.phase {
                case .loading: ProgressView()
                case .ready: content()
                case .failed(let error): FailedView(error: error) { await home.retry() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.page)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { settings }
            }
        }
    }
}
