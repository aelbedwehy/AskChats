import AskChatsCore
import SwiftUI

struct SidebarView: View {
    let model: AppModel
    @State private var collapsed: Set<String> = []

    var body: some View {
        // Read here, not inside the binding, so the list redraws when the selection changes elsewhere.
        let current = model.sidebarSelection
        let selection = Binding(get: { current }, set: { item in Task { await model.select(item) } })
        return List(selection: selection) {
            Section(Strings.Sidebar.numbers) {
                if model.numbers.isEmpty {
                    hint(Strings.Sidebar.noNumbers)
                }
                ForEach(model.numbers, id: \.self) { account in
                    NumberRow(model: model, account: account)
                        .tag(SidebarItem.account(account))
                        .contextMenu { NumberMenu(model: model, account: account) }
                }
            }
            Section(Strings.Sidebar.thisMac) {
                if model.places.groups.isEmpty {
                    hint(model.hasScanned ? Strings.Sidebar.noneFound : Strings.Sidebar.looking)
                }
                ForEach(model.places.groups) { group in
                    groupRows(group)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.environment.isDemo {
                DemoBadge().padding(Theme.Spacing.s).frame(maxWidth: .infinity).background(.bar)
            }
        }
    }

    /// An app with one profile is one row; more profiles fold under its name.
    @ViewBuilder private func groupRows(_ group: PlaceGroup) -> some View {
        if group.places.count == 1, let place = group.places.first {
            PlaceRow(model: model, place: place, title: group.title).tag(SidebarItem.place(place.id))
        } else {
            DisclosureGroup(isExpanded: isExpanded(group.id)) {
                ForEach(group.places) { place in
                    PlaceRow(model: model, place: place, title: place.title).tag(SidebarItem.place(place.id))
                }
            } label: {
                Label(group.title, systemImage: symbol(group))
                    .selectionDisabled()
            }
        }
    }

    private func symbol(_ group: PlaceGroup) -> String {
        group.places.first?.kind == .whatsAppMacApp ? "macwindow" : "globe"
    }

    private func isExpanded(_ id: String) -> Binding<Bool> {
        Binding(
            get: { !collapsed.contains(id) },
            set: { open in
                if open { collapsed.remove(id) } else { collapsed.insert(id) }
            })
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.callout).foregroundStyle(.secondary).selectionDisabled()
    }
}

/// A profile or app. One without WhatsApp stays quiet.
struct PlaceRow: View {
    let model: AppModel
    let place: Place
    let title: String

    var body: some View {
        let needsStep = place.hasWhatsApp && model.places.nextStep(for: place).isSetup
        HStack(spacing: Theme.Spacing.xs) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                Text(title).lineLimit(1)
                Text(subtitle)
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .opacity(place.hasWhatsApp ? 1 : 0.6)
            Spacer(minLength: 0)
            if needsStep {
                Image(systemName: "wrench.and.screwdriver")
                    .font(.caption)
                    .foregroundStyle(Theme.Colors.deletedMark)
                    .help(Strings.Setup.needsStep)
                    .accessibilityLabel(Strings.Setup.needsStep)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        if let account = place.account { return PhoneFormat.isolated(account) }
        return place.hasWhatsApp ? Strings.Setup.noNumberYet : Strings.Setup.noWhatsAppHere
    }
}

struct DemoBadge: View {
    var body: some View {
        Label(Strings.App.demoBadge, systemImage: "theatermasks")
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, Theme.Spacing.m)
            .padding(.vertical, Theme.Spacing.xs)
            .background(Theme.Colors.demoBadge, in: Capsule())
            .help(Strings.App.demoHelp)
            .accessibilityHint(Strings.App.demoHelp)
    }
}
