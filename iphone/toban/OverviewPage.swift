import SwiftUI
import TobanKit

/// The whole year: who has which roles in which week.
struct OverviewPage: View {
    @Environment(Household.self) private var home

    /// They grow with the text.
    @ScaledMetric(relativeTo: .caption2) private var weekWidth = 84
    @ScaledMetric(relativeTo: .title3) private var narrowest = 64

    var body: some View {
        let people = home.people
        let weeks = home.week.allOfYear
        let rota = home.rota(weeks: weeks.count)
        GeometryReader { space in
            let column = max(narrowest, (min(space.size.width, 900) - weekWidth) / CGFloat(max(people.count, 1)))
            let width = weekWidth + column * CGFloat(people.count)
            ScrollViewReader { table in
                ScrollView(width > space.size.width ? [.horizontal, .vertical] : .vertical) {
                    LazyVStack(spacing: 0, pinnedViews: .sectionHeaders) {
                        Section {
                            ForEach(weeks, id: \.number) { week in
                                row(week, people, rota[week.number - 1], column: column)
                            }
                        } header: {
                            names(people, column: column)
                        }
                    }
                    .frame(width: width)
                    .frame(maxWidth: .infinity)
                }
                .onAppear { table.scrollTo(home.week.number, anchor: UnitPoint(x: 0, y: 0.5)) }
            }
        }
        .refreshable { await home.reload() }
        .navigationTitle("Overview")
        .navigationBarTitleDisplayMode(.inline)
        // Otherwise the weeks can be seen above the names on an iPad.
        .toolbarBackground(.page, for: .navigationBar)
        .toolbarBackgroundVisibility(.visible, for: .navigationBar)
    }

    private func names(_ people: [Person], column: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text("CW").frame(width: weekWidth)
            ForEach(people) { person in
                Text(person.name)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, 4)
                    .frame(width: column)
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(.vertical, 10)
        .background(.page)
        .overlay(alignment: .bottom) { Divider() }
        // Each row says the names itself.
        .accessibilityHidden(true)
    }

    private func row(
        _ week: Week, _ people: [Person], _ holders: [String: [String]], column: CGFloat
    ) -> some View {
        let isCurrent = week == home.week
        let roles = home.roles
        return HStack(spacing: 0) {
            WeekLabel(week: week).frame(width: weekWidth)
            ForEach(people) { person in
                let theirs = roles.filter { holders[person.id]?.contains($0.name) ?? false }
                // As text, which goes on in a second line and then shrinks if
                // somebody has many roles.
                theirs.map { Text(Image(systemName: $0.symbol)) }.joined()
                    .font(.title3)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 4)
                    .frame(width: column)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        "\(person.name): \(theirs.map(\.name).formatted(.list(type: .and)))")
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 54)
        .opacity(week.number < home.week.number ? 0.45 : 1)
        // Ends where the lines do, and not under a bar at the side.
        .background(isCurrent ? Color.card : .clear, ignoresSafeAreaEdges: [])
        .overlay(alignment: .bottom) { Divider() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .id(week.number)
    }
}

extension [Text] {
    fileprivate func joined() -> Text {
        guard let first else { return Text(verbatim: "") }
        return dropFirst().reduce(first) { Text("\($0)  \($1)" as LocalizedStringKey) }
    }
}

private struct WeekLabel: View {
    let week: Week

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(week.number)").font(.headline)
            Text(verbatim: "\(day(week.monday)) – \(day(week.sunday))")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 4)
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.defaultDigits))
    }
}
