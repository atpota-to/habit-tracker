// A heading, an optional action and what they are about (docs/ios/port/
// 10-design-system.md §9.6; the web's `Section.jsx`). A section drawn as a
// panel is a `ConceptCard`.

import SwiftUI
import TrackerKit

/// A section's own link: "See all". VoiceOver hears the section's title after
/// it, unless its words already hold it.
struct SectionAction {
    var label: String
    var target: ActionTarget

    init(label: String, target: ActionTarget) {
        self.label = label
        self.target = target
    }
}

struct SectionBlock<Content: View>: View {
    private let title: String
    private let headingLevel: Int
    private let meta: String?
    private let action: SectionAction?
    private let content: Content

    /// - Parameter meta: Quieter words after the title, inside the heading:
    ///   "Evening check-in", "20:30 · 6 to go".
    init(
        title: String, headingLevel: Int = 2, meta: String? = nil, action: SectionAction? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.headingLevel = headingLevel
        self.meta = meta
        self.action = action
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHead(title: title, headingLevel: headingLevel, meta: meta, action: action)
                // Where a page's title starts: 6 inside the gutter.
                .padding(.leading, 6)
                .padding(.bottom, 2)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }
}

/// A section's heading and its action, on a line 44 high at the least. The
/// action goes under the heading at the largest text sizes.
struct SectionHead: View {
    let title: String
    var headingLevel = 2
    var meta: String?
    var action: SectionAction?
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(spacing: Space.s3))
        layout {
            heading.frame(maxWidth: .infinity, alignment: .leading)
            if let action {
                ActionLink(target: action.target) { Text(verbatim: action.label) }
                    .buttonStyle(.concept(.text, size: .sm))
                    .accessibilityLabel(Text(verbatim: A11yText.sectionActionName(label: action.label, title: title)))
                    // Its words end at the content's edge, near enough.
                    .padding(.trailing, -Space.s1)
                    .padding(.leading, textSize.isAccessibilitySize ? -Space.s2 : 0)
            }
        }
        .frame(minHeight: Size.target)
        .foregroundStyle(Palette.ink)
    }

    private var heading: some View {
        Group {
            if let meta {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) { words(meta) }
                    VStack(alignment: .leading, spacing: 0) { words(meta) }
                }
            } else {
                Text(verbatim: title).type(.section)
            }
        }
        .accessibilityElement(children: .combine)
        .heading(headingLevel)
    }

    @ViewBuilder private func words(_ meta: String) -> some View {
        Text(verbatim: title).type(.section)
        Text(verbatim: meta).type(.secondary).foregroundStyle(Palette.dim)
    }
}

#Preview("SectionBlock") {
    ScrollView {
        VStack(spacing: Space.s6) {
            SectionBlock(title: "Groups and challenges", action: SectionAction(label: "See all", target: .perform {})) {
                Text(verbatim: "Its rows").type(.body)
            }
            SectionBlock(title: "Evening check-in", meta: "20:30 · 6 to go") { Text(verbatim: "Its rows").type(.body) }
        }
        .padding()
    }
    .background(Palette.page)
}

#Preview("SectionBlock, large text") {
    SectionBlock(
        title: "Evening check-in", meta: "20:30 · 6 to go", action: SectionAction(label: "Edit", target: .perform {})
    ) { Text(verbatim: "Its rows").type(.body) }
        .padding()
        .dynamicTypeSize(.accessibility3)
        .preferredColorScheme(.dark)
}
