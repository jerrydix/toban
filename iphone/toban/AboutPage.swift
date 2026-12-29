import SwiftUI

struct AboutPage: View {
    var body: some View {
        Form {
            Group {
                Section {
                    LabeledContent("Version", value: version)
                    LabeledContent("Developer") { Text(verbatim: "Jeremy Dix") }
                }
                Section { WebPageLink("Privacy Policy", page: "privacy") }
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

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}
