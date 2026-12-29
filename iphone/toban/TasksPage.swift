import SwiftUI
import TobanKit

/// This week: the user's own chores on one large card, and a small one for each
/// flatmate below, or beside it where there is room.
struct TasksPage: View {
    @Environment(Household.self) private var home
    @Namespace private var cards

    var body: some View {
        GeometryReader { space in
            let columns = home.livesAlone || !home.flatmates.isEmpty ? Columns(in: space) : nil
            // The same cards in both, so nothing starts anew when a phone is unfolded.
            let layout = columns.map { AnyLayout(HStackLayout(alignment: .top, spacing: $0.gap)) }
                ?? AnyLayout(VStackLayout(spacing: 12))
            ScrollView {
                layout {
                    OwnCard()
                        // Not as high as a long column of flatmates, or its end
                        // would be out of sight.
                        .frame(minHeight: columns.map { _ in space.size.height - 16 })
                        .fixedSize(horizontal: false, vertical: columns != nil)
                        .frame(width: columns?.first)
                        .padding(.horizontal, columns == nil ? 16 : 0)
                    if home.livesAlone {
                        InviteCard()
                            .padding(.horizontal, columns == nil ? 16 : 0)
                    } else if !home.flatmates.isEmpty {
                        FlatmateCards(cards: cards, isColumn: columns != nil)
                    }
                }
                .padding(.vertical, 8)
                .padding(.horizontal, columns == nil ? 0 : 16)
                .frame(maxWidth: columns == nil ? 600 : 1000)
                // Fills the screen, and grows beyond it if there is more to do.
                .frame(maxWidth: .infinity, minHeight: space.size.height)
                // Somebody moves in or out.
                .animation(.default, value: home.flatmates)
            }
            .refreshable { await home.reload() }
        }
        .navigationTitle("Tasks")
        .toolbarTitleDisplayMode(.inlineLarge)
        .navigationDestination(for: Person.self) { person in
            FlatmatePage(person: person)
                .navigationTransition(.zoom(sourceID: person.id, in: cards))
        }
    }
}

/// Two columns side by side, in a space that is wide rather than high.
private struct Columns {
    /// The width of the first. The second gets the rest.
    var first: CGFloat?
    var gap: CGFloat = 16

    init?(in space: GeometryProxy) {
        guard space.size.width > max(space.size.height, 600) else { return nil }
        guard #available(iOS 27.1, *) else { return }
        // On a phone that folds, no card lies across the fold. Also while it is
        // flat, so that nothing moves when it is folded a little.
        let folds = space.reservedRegions(kind: .division, options: .includeInactive)
        guard let fold = folds.first(where: { $0.frame.height > $0.frame.width })?.frame else { return }
        gap = max(gap, fold.width)
        first = fold.midX - gap / 2 - 16
    }
}

private struct OwnCard: View {
    @Environment(Household.self) private var home
    @State private var problem: Problem?

    var body: some View {
        let roles = home.roles().filter { !$0.chores.isEmpty }
        VStack(alignment: .leading, spacing: 0) {
            if roles.isEmpty {
                nothing.frame(maxHeight: .infinity)
            } else {
                ForEach(roles, id: \.name) { role in
                    Text(role.name)
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 14)
                        .padding(.bottom, 4)
                    ForEach(role.chores, id: \.name) { chore in
                        Toggle(isOn: tick([(role, chore)])) {
                            ItemLabel(name: chore.name, symbol: chore.symbol)
                        }
                    }
                }
                Spacer(minLength: 12)
                Divider()
                Toggle(isOn: tick(roles.flatMap { role in role.chores.map { (role, $0) } })) {
                    ItemLabel(name: String(localized: "Finished all tasks"), symbol: "checklist.checked")
                }
                .padding(.vertical, 6)
            }
        }
        .toggleStyle(TickStyle())
        .padding(.horizontal, 18)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card()
        .alert($problem)
    }

    @ViewBuilder private var nothing: some View {
        if !home.isActive {
            ContentUnavailableView(
                "You are not available to work.", systemImage: "moon.zzz",
                description: Text("No chores are assigned to you."))
        } else if home.roles.allSatisfy({ $0.chores.isEmpty }) {
            ContentUnavailableView(
                "No tasks yet", systemImage: "checklist", description: Text("Add roles & chores in Settings"))
        } else {
            ContentUnavailableView(
                "No chores are assigned to you.", systemImage: "sofa",
                description: Text("No chores this week. Time to relax!"))
        }
    }

    /// On when all of `chores` are done, and changes all of them.
    private func tick(_ chores: [(Role, Chore)]) -> Binding<Bool> {
        Binding {
            chores.allSatisfy { home.isDone($1, in: $0) }
        } set: { done in
            Task {
                do { try await home.tick(chores, done: done) } catch { problem = .notSaved }
            }
        }
    }
}

/// A circle to tick at the end of the row, like in Reminders. The whole row
/// reacts to a tap.
private struct TickStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View { TickRow(configuration: configuration) }
}

private struct TickRow: View {
    let configuration: ToggleStyleConfiguration
    /// Not every change is a tap: the user may have ticked it on another device.
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            configuration.isOn.toggle()
        } label: {
            HStack {
                configuration.label
                    .strikethrough(configuration.isOn)
                    .opacity(configuration.isOn ? 0.6 : 1)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: configuration.isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(configuration.isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.vertical, 4)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(.snappy, value: configuration.isOn)
        .sensoryFeedback(.selection, trigger: taps)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

// MARK: - Flatmates

/// In place of the flatmates, for as long as there are none.
private struct InviteCard: View {
    var body: some View {
        NavigationLink {
            InvitePage()
        } label: {
            Label("Invite Flatmates", systemImage: "person.badge.plus")
                .fontWeight(.medium)
                .foregroundStyle(.tint)
                .padding(18)
                .frame(maxWidth: .infinity)
                .card()
        }
        .buttonStyle(CardButtonStyle())
    }
}

private struct FlatmateCards: View {
    @Environment(Household.self) private var home
    let cards: Namespace.ID
    let isColumn: Bool

    var body: some View {
        if isColumn {
            // As high as the user's own card together.
            VStack(spacing: 12) {
                ForEach(home.flatmates) { link($0) }
            }
        } else {
            // Up to three share the width. More of them go on to the side.
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(home.flatmates) { person in
                        link(person)
                            .containerRelativeFrame(
                                .horizontal, count: min(home.flatmates.count, 3), spacing: 12)
                    }
                }
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .scrollClipDisabled()
        }
    }

    private func link(_ person: Person) -> some View {
        NavigationLink(value: person) { FlatmateCard(person: person, fillsHeight: isColumn) }
            .buttonStyle(CardButtonStyle())
            .matchedTransitionSource(id: person.id, in: cards) {
                $0.clipShape(.rect(cornerRadius: 26, style: .continuous))
            }
    }
}

private struct FlatmateCard: View {
    @Environment(Household.self) private var home
    let person: Person
    let fillsHeight: Bool

    var body: some View {
        let ticks = home.roles(of: person).flatMap { role in role.chores.map { home.isDone($0, in: role) } }
        let done = ticks.count { $0 }
        VStack(spacing: 10) {
            Text(person.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Ring(done: done, of: ticks.count)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(person.name)
        .accessibilityValue(ticks.isEmpty ? Text("No chores this week. Time to relax!") : Text("\(done) of \(ticks.count) done"))
        .accessibilityAddTraits(.isButton)
    }
}

/// How far somebody is.
private struct Ring: View {
    let done: Int
    let count: Int
    @ScaledMetric private var size = 58

    init(done: Int, of count: Int) {
        self.done = done
        self.count = count
    }

    var body: some View {
        let isFinished = count > 0 && done == count
        ZStack {
            Circle().stroke(.primary.opacity(0.15), lineWidth: 6)
            Circle()
                .trim(from: 0, to: count == 0 ? 0 : Double(done) / Double(count))
                .stroke(
                    isFinished ? Color.finished : .accentColor, style: .init(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Group {
                if count == 0 {
                    Image(systemName: "sofa").foregroundStyle(.secondary)
                } else {
                    Text(verbatim: "\(done)/\(count)").monospacedDigit()
                }
            }
            .font(.subheadline)
            .minimumScaleFactor(0.6)
            .lineLimit(1)
            .padding(8)
        }
        .frame(width: size, height: size)
        .animation(.smooth, value: done)
    }
}

/// What a flatmate has to do this week. Only they can tick it.
private struct FlatmatePage: View {
    @Environment(Household.self) private var home
    let person: Person

    var body: some View {
        let roles = home.roles(of: person)
        List {
            ForEach(roles, id: \.name) { role in
                Section(role.name) {
                    ForEach(role.chores, id: \.name) { chore in
                        let isDone = home.isDone(chore, in: role)
                        HStack {
                            ItemLabel(name: chore.name, symbol: chore.symbol)
                            Spacer()
                            if isDone {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.finished)
                                    .accessibilityHidden(true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(isDone ? .isSelected : [])
                        .animation(.snappy, value: isDone)
                    }
                    .listRowBackground(Color.row)
                }
            }
        }
        .tobanList()
        .overlay {
            if roles.allSatisfy({ $0.chores.isEmpty }) { nothing(hasRoles: !roles.isEmpty) }
        }
        .refreshable { await home.reload() }
        .navigationTitle(person.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private func nothing(hasRoles: Bool) -> some View {
        if home.roles.allSatisfy({ $0.chores.isEmpty }) {
            ContentUnavailableView(
                "No tasks yet", systemImage: "checklist", description: Text("Add roles & chores in Settings"))
        } else if hasRoles {
            ContentUnavailableView(
                "No chores for this role", systemImage: "checklist",
                description: Text("Add roles & chores in Settings"))
        } else {
            ContentUnavailableView(
                "\(person.name) has the week off", systemImage: "sofa",
                description: Text("No chores this week. Time to relax!"))
        }
    }
}
