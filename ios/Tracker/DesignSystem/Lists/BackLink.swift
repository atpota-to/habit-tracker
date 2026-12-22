// The way up from a page: "‹ Friends" (docs/ios/port/10-design-system.md §9.6;
// the web's `BackLink.jsx`). A page with the system's bar has the system's
// back button; this is for one that draws its own top (a tracker's solid) or
// was opened cold.

import SwiftUI
import TrackerKit

/// The way back a `PageHeader` or a `SolidHero` draws.
struct BackTarget {
    /// The place's name: "Friends".
    var label: String
    var target: ActionTarget
    /// The words already say Back.
    var plain: Bool
    /// A way on that isn't back: "What is [App name]?".
    var link: Bool

    init(label: String, target: ActionTarget, plain: Bool = false, link: Bool = false) {
        self.label = label
        self.target = target
        self.plain = plain
        self.link = link
    }
}

struct BackLink: View {
    private let parent: String
    private let plain: Bool
    private let link: Bool
    private let target: ActionTarget

    /// - Parameters:
    ///   - parent: The place it goes back to. VoiceOver hears "Back to" first.
    ///   - plain: Its words already say Back, so they are its whole name.
    ///   - link: It isn't a way back: a text button, with no chevron.
    init(_ parent: String, plain: Bool = false, link: Bool = false, target: ActionTarget) {
        self.parent = parent
        self.plain = plain
        self.link = link
        self.target = target
    }

    init(_ back: BackTarget) {
        self.init(back.label, plain: back.plain, link: back.link, target: back.target)
    }

    var body: some View {
        if link {
            ActionLink(target: target) { Text(verbatim: parent).multilineTextAlignment(.leading) }
                .buttonStyle(.concept(.text, size: .sm))
        } else {
            ActionLink(target: target) {
                HStack(spacing: 2) {
                    ConceptIconView(.chevronLeft, size: 22, relativeTo: .callout, weight: .bold).padding(.leading, -2)
                    Text(verbatim: parent).type(.row).multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(BackStyle())
            .accessibilityLabel(Text(verbatim: plain ? parent : A11yText.backLabel(to: parent)))
        }
    }

    /// In the colour of where it sits, so it works on a solid.
    private struct BackStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            let shape: RoundedRectangle = .rounded(Radius.segment)
            configuration.label
                .padding(.horizontal, Space.s2)
                .frame(minHeight: Size.target)
                .contentShape(shape)
                .pressState(configuration.isPressed, in: shape)
        }
    }
}

/// The way back and the page's own buttons, on one line. At the largest text
/// sizes the buttons go under it when both don't fit.
struct BackBar<Actions: View>: View {
    let back: BackTarget?
    /// How far a `link`'s words are moved in, to start where the title does.
    let linkInset: CGFloat
    let spacing: CGFloat
    @ViewBuilder let actions: Actions
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s2) {
                    way.fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                    buttons
                }
                VStack(alignment: .leading, spacing: 0) {
                    way
                    buttons
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            HStack(spacing: Space.s2) {
                way
                Spacer(minLength: 0)
                buttons
            }
        }
    }

    @ViewBuilder private var way: some View {
        if let back { BackLink(back).padding(.leading, back.link ? linkInset : 0) }
    }

    private var buttons: some View { HStack(spacing: spacing) { actions } }
}

#Preview("BackLink") {
    VStack(alignment: .leading) {
        BackLink("Friends", target: .perform {})
        BackLink("Back", plain: true, target: .perform {})
        BackLink("What is [App name]?", link: true, target: .perform {})
        BackLink("Trackers", target: .perform {})
            .foregroundStyle(TrackerLabel.brick.palette.onSolid)
            .background(TrackerLabel.brick.palette.solid)
    }
    .padding()
    .background(Palette.page)
}

#Preview("BackLink, dark, large text") {
    BackLink("Groups and challenges", target: .perform {})
        .padding()
        .background(Palette.page)
        .dynamicTypeSize(.accessibility2)
        .preferredColorScheme(.dark)
}
