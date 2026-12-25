// The iPad's navigation column (docs/ios/port/10-design-system.md §9.12; the
// web's `shell/Sidebar.jsx`): the app, its four places, New tracker, the next
// check-in, then whose account it is and how the sync stands.
// `App/AppSidebar.swift` fills it.

import SwiftUI
import TrackerKit

/// The next check-in, the column's one dark thing.
struct SidebarCheckin {
    var name: String
    /// How much of it is left: "6 to go".
    var text: String
    var startLabel: String
    var run: () -> Void

    init(name: String, text: String, startLabel: String = DesignStrings.start, run: @escaping () -> Void) {
        self.name = name
        self.text = text
        self.startLabel = startLabel
        self.run = run
    }
}

struct SidebarAccount {
    var name: String
    /// With its @; "" draws none.
    var handle: String
    var initials: String?
    var avatarURL: URL?
    var run: () -> Void

    init(
        name: String, handle: String = "", initials: String? = nil, avatarURL: URL? = nil, run: @escaping () -> Void
    ) {
        self.name = name
        self.handle = handle
        self.initials = initials
        self.avatarURL = avatarURL
        self.run = run
    }
}

struct SidebarColumn<Sync: View>: View {
    typealias NewTracker = (label: String, kbd: String?, run: () -> Void)

    private let appName: String
    @Binding private var selection: Place
    private let badges: [Place: Int]
    private let badgeWords: [Place: String]
    private let newTracker: NewTracker
    private let checkin: SidebarCheckin?
    private let account: SidebarAccount?
    private let sync: Sync
    @Environment(\.dynamicTypeSize) private var textSize
    /// The line a badge's figure is on: one figure is in a circle, however tall.
    @ScaledMetric(relativeTo: .caption) private var badgeLine: CGFloat = 16

    /// - Parameters:
    ///   - selection: The place of the page that is showing, which keeps it on
    ///     the pages further in. Set again when the current one is pressed.
    ///   - badges: How many things wait in a place.
    ///   - badgeWords: What VoiceOver says of a badge, "3 new" unless said.
    ///   - sync: The sync words under the account; nothing once synced.
    init(
        appName: String = AppInfo.name, selection: Binding<Place>, badges: [Place: Int] = [:],
        badgeWords: [Place: String] = [:], newTracker: NewTracker, checkin: SidebarCheckin? = nil,
        account: SidebarAccount? = nil, @ViewBuilder sync: () -> Sync = { EmptyView() }
    ) {
        self.appName = appName
        _selection = selection
        self.badges = badges
        self.badgeWords = badgeWords
        self.newTracker = newTracker
        self.checkin = checkin
        self.account = account
        self.sync = sync()
    }

    var body: some View {
        // The account keeps to the bottom edge until the column is taller than
        // the screen, and then it scrolls with the rest.
        ViewThatFits(in: .vertical) {
            column
            ScrollView { column }.scrollBounceBehavior(.basedOnSize)
        }
        .background { Palette.surface.ignoresSafeArea() }
        .overlay(alignment: .trailing) { Palette.rule.frame(width: 1).ignoresSafeArea().accessibilityHidden(true) }
        .surfaceTone(.page)
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: Space.s6) {
            brand
            VStack(spacing: Space.s1) {
                ForEach(Place.allCases, id: \.self) { row($0) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: DesignStrings.places))
            newTrackerButton
            // As tall as their words: the space between would take the lines of
            // a name that wraps.
            if let checkin { SidebarCheckinBlock(checkin: checkin).fixedSize(horizontal: false, vertical: true) }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: Space.s1) {
                if let account { accountButton(account) }
                sync
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(EdgeInsets(top: Space.s7, leading: Space.s4, bottom: Space.s6, trailing: Space.s4))
    }

    private var brand: some View {
        HStack(spacing: 10) {
            AppMark().accessibilityHidden(true)
            Text(verbatim: appName).type(.buttonSm).foregroundStyle(Palette.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, Space.s2)
    }

    private func row(_ place: Place) -> some View {
        let isCurrent = place == selection
        let badge = badges[place] ?? 0
        return Button { selection = place } label: {
            HStack(spacing: Space.s3) {
                Image(systemName: isCurrent ? place.currentSymbol : place.symbol)
                    .font(.system(size: 17, weight: .semibold)).frame(width: Size.icon, height: Size.icon)
                    .accessibilityHidden(true)
                Text(verbatim: place.label).type(.rowSm, weight: isCurrent ? .heavy : .bold)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if badge > 0 {
                    Text(verbatim: A11yText.badgeText(badge)).type(.micro, weight: .heavy)
                        .foregroundStyle(Palette.onInk)
                        .padding(.horizontal, 6)
                        .frame(minWidth: max(badgeLine, 22), minHeight: 22)
                        .background(Palette.ink, in: .capsule)
                }
            }
            .foregroundStyle(isCurrent ? Palette.ink : Palette.ink3)
            .padding(.horizontal, Space.s3)
            .frame(maxWidth: .infinity, minHeight: Size.target)
            .background(isCurrent ? Palette.fillOn : .clear, in: .rounded(Radius.nav))
        }
        .buttonStyle(SidebarButtonStyle())
        .accessibilityLabel(Text(verbatim: place.label))
        .accessibilityValue(Text(verbatim: badge > 0 ? badgeWords[place] ?? A11yText.badgeWords(badge) : ""))
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private var newTrackerButton: some View {
        Button(action: newTracker.run) {
            HStack(spacing: 10) {
                ConceptIconView(.plus, size: 18, scales: false)
                Text(verbatim: newTracker.label).type(.rowSm, weight: .bold)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                // The largest words need its room.
                if let kbd = newTracker.kbd, !textSize.isAccessibilitySize { KbdHint(kbd) }
            }
            .foregroundStyle(Palette.ink)
            .padding(.leading, Space.s3)
            .padding(.trailing, 10)
            .frame(maxWidth: .infinity, minHeight: Size.target)
            .innerRing(Palette.line, width: 1.5, in: .rounded(Radius.nav))
        }
        .buttonStyle(SidebarButtonStyle())
        .accessibilityLabel(Text(verbatim: newTracker.label))
    }

    private func accountButton(_ account: SidebarAccount) -> some View {
        Button(action: account.run) {
            HStack(spacing: 10) {
                Avatar(name: account.name, initials: account.initials, size: .s36, imageURL: account.avatarURL)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: account.name).type(.secondary, weight: .heavy).foregroundStyle(Palette.ink)
                        .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                    if !account.handle.isEmpty {
                        Text(verbatim: HandleBreaks.text(account.handle)).type(.micro, weight: .medium).foregroundStyle(Palette.dim)
                            .lineLimit(textSize.isAccessibilitySize ? 3 : 1)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Space.s2)
        }
        .buttonStyle(SidebarButtonStyle())
        // The handle as it is, without the breaks it is drawn with.
        .accessibilityLabel(Text(verbatim: [account.name, account.handle].filter { !$0.isEmpty }.joined(separator: ", ")))
    }
}

private struct SidebarCheckinBlock: View {
    let checkin: SidebarCheckin
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: checkin.name).type(.micro, weight: .bold).foregroundStyle(Palette.dim)
                .lineLimit(textSize.isAccessibilitySize ? 2 : 1)
                .padding(.leading, Space.s1)
            Button(action: checkin.run) {
                // Large words go over Start and wrap: beside it "6 to go" was
                // cut to "6".
                let stacks = textSize >= .xxxLarge
                let layout = stacks
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s2))
                layout {
                    Text(verbatim: checkin.text).type(.secondary, weight: .heavy)
                        .lineLimit(stacks ? nil : 1).minimumScaleFactor(stacks ? 1 : 0.6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: Space.s1) {
                        Text(verbatim: checkin.startLabel).type(.secondary, weight: .bold).fixedSize()
                        ConceptIconView(.arrowRight, size: 14, relativeTo: .subheadline)
                    }
                    .foregroundStyle(Palette.checkinSidebarGoInk)
                    .padding(.horizontal, 6)
                    .frame(minHeight: 28)
                    .background(Palette.checkinSidebarGo, in: .capsule)
                    .padding(stacks ? .leading : .trailing, -6)
                }
                .padding(.vertical, stacks ? Space.s2 : 0)
                .foregroundStyle(Palette.checkinInk)
                .padding(.horizontal, Space.s3)
                .frame(maxWidth: .infinity, minHeight: Size.target)
                .background(Palette.checkinSidebar, in: .rounded(Radius.nav))
                .solidRing(in: .rounded(Radius.nav))
            }
            .buttonStyle(SidebarButtonStyle())
        }
        // One button, by all its words: a name drawn above it and hidden would
        // be text VoiceOver never finds.
        .accessibilityElement(children: .combine)
        .accessibilityLabel(
            Text(verbatim: A11yText.sidebarCheckinLabel(
                text: checkin.text, startLabel: checkin.startLabel, name: checkin.name)))
        .padding(.horizontal, Space.s1)
    }
}

private struct SidebarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.nav)
        configuration.label.contentShape(shape).pressState(configuration.isPressed, in: shape)
    }
}

#Preview("SidebarColumn", traits: .fixedLayout(width: 232, height: 620)) {
    @Previewable @State var place = Place.trackers
    SidebarColumn(
        selection: $place, badges: [.you: 5], newTracker: (DesignStrings.newTracker, "N", {}),
        checkin: SidebarCheckin(name: "Evening check-in", text: "6 to go") {},
        account: SidebarAccount(name: "Alex Rivera", handle: "@alexrivera.bsky.social") {}
    ) {
        Text(verbatim: "Offline · 3 changes to sync").type(.micro, weight: .semibold).foregroundStyle(Palette.dim)
            .padding(.horizontal, Space.s2)
    }
}
