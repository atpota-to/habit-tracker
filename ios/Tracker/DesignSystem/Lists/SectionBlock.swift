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
            SectionHead(title: title, headingLevel: headingLevel, meta: meta, action: action).sectionHeadInset()
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
    }
}

extension EnvironmentValues {
    /// The sections here are a panel's: a small quiet title close over its rows,
    /// as the iPad's inspector draws them (DD3).
    @Entry var compactSections = false
}

extension View {
    /// Where a section's head sits over its content.
    func sectionHeadInset() -> some View { modifier(SectionHeadInset()) }
}

private struct SectionHeadInset: ViewModifier {
    @Environment(\.compactSections) private var compact

    func body(content: Content) -> some View {
        content
            // On a page, where its title starts: 6 inside the gutter.
            .padding(.leading, compact ? 0 : 6)
            .padding(.bottom, compact ? 6 : 2)
    }
}

/// An action's words, on one line wherever that fits. Measured on one line and
/// then given a hair less, a plain text wraps in the height of that line, over
/// what stands above and below it.
struct SectionActionWords: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: words).fixedSize()
            Text(verbatim: words)
        }
    }
}

/// Where a section's action stands: its words end at the content's edge, near
/// enough, or start where the title does once it is under it.
struct SectionActionInset: ViewModifier {
    @Environment(\.dynamicTypeSize) private var textSize

    func body(content: Content) -> some View {
        let stacks = textSize.isAccessibilitySize
        // Moved, not padded by less than nothing: the words keep the width they
        // were measured at.
        content
            .padding(.trailing, stacks ? 0 : -Space.s1)
            .offset(x: stacks ? -Space.s2 : 0)
    }
}

/// A section's heading and its action, on a line 44 high at the least. The
/// action goes under the heading at the largest text sizes.
struct SectionHead<End: View>: View {
    private let title: String
    private let headingLevel: Int
    private let meta: String?
    private let action: SectionAction?
    private let end: End
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.compactSections) private var compact

    /// - Parameter end: What stands at the line's end besides the action: a
    ///   month's total and its arrows. VoiceOver reads the heading, then what has
    ///   a sort priority of 1, then the rest.
    init(
        title: String, headingLevel: Int = 2, meta: String? = nil, action: SectionAction? = nil,
        @ViewBuilder end: () -> End = { EmptyView() }
    ) {
        self.title = title
        self.headingLevel = headingLevel
        self.meta = meta
        self.action = action
        self.end = end()
    }

    var body: some View {
        let stacks = textSize.isAccessibilitySize
        // With more than an action at its end the line wraps where it's full;
        // a quiet one's words wrap in their own place, and a meta goes under
        // its title first.
        let wraps = !stacks && !compact && meta == nil && End.self != EmptyView.self
        let layout = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : wraps ? AnyLayout(FlowLayout(spacing: Space.s3, lineSpacing: 2, lines: .spread)) : AnyLayout(HStackLayout(spacing: Space.s3))
        layout {
            heading.frame(maxWidth: wraps ? nil : .infinity, alignment: .leading)
                // VoiceOver goes by where a thing starts, and a button starts
                // higher than the words beside it.
                .accessibilitySortPriority(2)
            Group {
                end
                if let action {
                    ActionLink(target: action.target) { SectionActionWords(action.label) }
                        .buttonStyle(.concept(.text, size: .sm))
                        .accessibilityLabel(Text(verbatim: A11yText.sectionActionName(label: action.label, title: title)))
                        .modifier(SectionActionInset())
                }
            }
            // A quiet title keeps its own line's height: a button reaches over
            // its edges.
            .padding(.vertical, compact && !stacks ? (TypeRole.secondary.spec.line - Size.target) / 2 : 0)
        }
        .frame(minHeight: compact ? nil : Size.target)
        .foregroundStyle(Palette.ink)
        .accessibilityElement(children: .contain)
    }

    private var heading: some View {
        Group {
            if compact {
                Text(verbatim: [title, meta].compactMap { $0 }.joined(separator: " · "))
                    .type(.secondary, weight: .bold).foregroundStyle(Palette.dim)
            } else if let meta {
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

/// A container of its own, so that a sort priority in it is only among its
/// parts. VoiceOver goes by how high a thing starts, and a button of 44 starts
/// higher than the line of words it stands beside.
struct ReadInOrder: ViewModifier {
    let isOn: Bool

    func body(content: Content) -> some View {
        if isOn { content.accessibilityElement(children: .contain) } else { content }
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
