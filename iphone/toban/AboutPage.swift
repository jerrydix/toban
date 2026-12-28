import SwiftUI
import TobanKit

struct AboutPage: View {
    @Environment(Session.self) private var session

    var body: some View {
        Form {
            Group {
                Section {
                    LabeledContent("Version", value: version)
                    LabeledContent("Developer") { Text(verbatim: "Jeremy Dix") }
                }
                Section { Link("Privacy Policy", destination: privacyPolicy) }
                Section {
                    link("GitHub", "https://github.com/jerrydix")
                    link("Itch.io", "https://chernogop.itch.io/")
                    link("LinkedIn", "https://www.linkedin.com/in/jeremy-dix-805215235/")
                }
            }
            .listRowBackground(Color.row)
        }
        .tobanList()
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func link(_ name: String, _ address: String) -> some View {
        Link(destination: URL(string: address)!) { Text(verbatim: name) }
    }

    /// web/privacy.html, which has both languages on one page.
    private var privacyPolicy: URL {
        let language = Bundle.main.preferredLocalizations[0] == "de" ? "de" : "en"
        return URL(string: "/privacy.html#\(language)", relativeTo: session.server.url)!.absoluteURL
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
