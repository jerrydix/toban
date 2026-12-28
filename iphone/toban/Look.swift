import SwiftUI
import TobanKit

/// The colours the user has chosen for the app.
enum Appearance: String, CaseIterable {
    case system, light, dark

    static let key = "appearance"

    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var name: LocalizedStringKey {
        switch self {
        case .system: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

extension View {
    /// The cream of the app instead of the grey that lists usually have.
    func tobanList() -> some View {
        scrollContentBackground(.hidden).background(.page)
    }

    func card() -> some View {
        background(.card, in: .rect(cornerRadius: 26, style: .continuous))
    }
}

/// Gives way a little while a finger is on it.
struct CardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// A symbol and a name. All symbols take up the same room, so that the names
/// line up.
struct ItemLabel: View {
    let name: String
    let symbol: String
    @ScaledMetric private var width = 30

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .foregroundStyle(.tint)
                .frame(width: width)
                .accessibilityHidden(true)
            Text(name)
        }
    }
}

// MARK: - When something goes wrong

/// What to tell the user about something that did not work.
struct Problem {
    let title: LocalizedStringKey
    var message: LocalizedStringKey?

    static let notSaved = Problem(title: "Not saved", message: "Please check your connection and try again.")

    init(title: LocalizedStringKey, message: LocalizedStringKey? = nil) {
        self.title = title
        self.message = message
    }

    init(_ error: any Error) {
        switch error {
        case Apartments.Refusal.nameTaken:
            self.init(title: "This name is already taken. Please choose another one.")
        case Apartments.Refusal.full:
            self.init(title: "This WG is full, you cannot join.")
        case Apartments.Refusal.missing:
            self.init(title: "This WG no longer exists.")
        case _ where isUnreachable(error):
            self.init(title: "No connection to the server.")
        default:
            self.init(title: "Something went wrong", message: "Please try again.")
        }
    }
}

extension View {
    func alert(_ problem: Binding<Problem?>) -> some View {
        alert(
            problem.wrappedValue.map { Text($0.title) } ?? Text(verbatim: ""),
            isPresented: Binding { problem.wrappedValue != nil } set: { if !$0 { problem.wrappedValue = nil } },
            presenting: problem.wrappedValue
        ) { _ in
            // Without buttons iOS adds "OK".
        } message: { problem in
            if let message = problem.message { Text(message) }
        }
    }
}

/// In place of something that could not be loaded.
struct FailedView: View {
    let error: any Error
    let retry: () async -> Void

    var body: some View {
        let problem = Problem(error)
        ContentUnavailableView {
            Label(problem.title, systemImage: isUnreachable(error) ? "wifi.slash" : "exclamationmark.triangle")
        } description: {
            if let message = problem.message { Text(message) }
        } actions: {
            Button("Try Again") { Task { await retry() } }
                .buttonStyle(.bordered)
        }
    }
}
