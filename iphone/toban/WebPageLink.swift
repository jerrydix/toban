import SwiftUI
import TobanKit

/// Opens one of the pages in web/ that have English and German in one file.
struct WebPageLink: View {
    @Environment(Session.self) private var session
    let title: LocalizedStringKey
    let page: String
    /// How far above and below the text it still reacts.
    let reach: CGFloat

    init(_ title: LocalizedStringKey, page: String, reach: CGFloat = 0) {
        self.title = title
        self.page = page
        self.reach = reach
    }

    var body: some View {
        Link(destination: address) {
            Text(title).padding(.vertical, reach).contentShape(.rect)
        }
        .padding(.vertical, -reach)
    }

    private var address: URL {
        let language = Bundle.main.preferredLocalizations[0] == "de" ? "de" : "en"
        return URL(string: "/\(page).html#\(language)", relativeTo: session.server.url)!.absoluteURL
    }
}
