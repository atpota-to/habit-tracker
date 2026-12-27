// A group that folds into one row: "Morning check-in · Done 07:12 · 2"
// (docs/ios/port/10-design-system.md §9.6; the web's `Disclosure.jsx`).

import SwiftUI
import TrackerKit

/// How a disclosure's row is drawn.
nonisolated enum DisclosureLook: Sendable {
    /// A sunken row.
    case plain
    /// A row of an editor, with controls beside it: its name keeps its words
    /// whole, what follows drops under it when they don't fit, and on the
    /// iPad's canvas, where a sunken row barely shows, it is a surface with a
    /// ring.
    case editor
}

struct ConceptDisclosure<Content: View>: View {
    private let title: String
    private let meta: String?
    private let icon: ConceptIcon?
    private let headingLevel: Int
    private let look: DisclosureLook
    @Binding private var isExpanded: Bool
    private let content: Content

    /// - Parameters:
    ///   - meta: Quieter words at the row's end.
    ///   - content: Built only while the row is open.
    init(
        title: String, meta: String? = nil, icon: ConceptIcon? = nil, headingLevel: Int = 2, look: DisclosureLook = .plain,
        isExpanded: Binding<Bool>, @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.meta = meta
        self.icon = icon
        self.headingLevel = headingLevel
        self.look = look
        _isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row
            if isExpanded {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Space.s2)
            }
        }
    }

    private var row: some View {
        Button { isExpanded.toggle() } label: {
            DisclosureWords(title: title, meta: meta, icon: icon, look: look, isExpanded: isExpanded)
        }
        .buttonStyle(DisclosureStyle(look: look))
        .accessibilityLabel(Text(verbatim: [title, meta].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityValue(ExpandedWords.of(isExpanded))
        .heading(headingLevel)
    }
}

extension ConceptDisclosure where Content == DisclosureGap {
    /// The row alone, for a caller that draws what it opens itself, after
    /// controls of its own beside the row. It leaves the same room under it.
    init(
        title: String, meta: String? = nil, icon: ConceptIcon? = nil, headingLevel: Int = 2, look: DisclosureLook = .plain, isExpanded: Binding<Bool>
    ) {
        self.init(title: title, meta: meta, icon: icon, headingLevel: headingLevel, look: look, isExpanded: isExpanded) {
            DisclosureGap()
        }
    }
}

/// Nothing, under a row that opens something the caller draws.
struct DisclosureGap: View {
    var body: some View { Color.clear.frame(height: 0) }
}

private struct DisclosureWords: View {
    let title: String
    let meta: String?
    let icon: ConceptIcon?
    let look: DisclosureLook
    let isExpanded: Bool
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            if let icon { ConceptIconView(icon, size: 18, relativeTo: .subheadline) }
            // At the largest text sizes what follows the title goes under it.
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                : AnyLayout(HStackLayout(spacing: 10))
            if look == .editor, let meta {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        name.fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                        words(meta).fixedSize()
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        name
                        words(meta)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                layout {
                    name.frame(maxWidth: .infinity, alignment: .leading)
                    if let meta { words(meta).layoutPriority(1) }
                }
            }
            ConceptIconView(.chevronDown, size: 16, relativeTo: .subheadline)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .animation(Motion.quick.unless(reduceMotion), value: isExpanded)
        }
    }

    private var name: some View {
        Text(verbatim: title).type(.rowSm, weight: .heavy).multilineTextAlignment(.leading)
    }

    private func words(_ meta: String) -> some View {
        Text(verbatim: meta).type(.caption, weight: .semibold).foregroundStyle(Palette.dim).multilineTextAlignment(.leading)
    }
}

private struct DisclosureStyle: ButtonStyle {
    let look: DisclosureLook

    func makeBody(configuration: Configuration) -> some View {
        Drawing(label: configuration.label, look: look, isPressed: configuration.isPressed)
    }

    private struct Drawing<Label: View>: View {
        let label: Label
        let look: DisclosureLook
        let isPressed: Bool
        @Environment(\.layoutMode) private var layout
        @State private var isHovered = false

        var body: some View {
            let shape: RoundedRectangle = .rounded(Radius.field)
            let isRaised = look == .editor && layout == .desktop
            label
                .padding(.vertical, Space.s1)
                .padding(.leading, 14)
                .padding(.trailing, Space.s3)
                .frame(maxWidth: .infinity, minHeight: Size.disclosureRowH)
                .background(isHovered ? Palette.fill : isRaised ? Palette.surface : Palette.sunken, in: shape)
                .innerRing(isRaised ? Palette.line : .clear, in: shape)
                .contentShape(shape)
                .pressState(isPressed, in: shape, hover: .own)
                .foregroundStyle(Palette.ink)
                .animation(Motion.quick, value: isHovered)
                .onHover { isHovered = $0 }
        }
    }
}

/// What VoiceOver hears of a button that opens something in place.
nonisolated enum ExpandedWords {
    static func of(_ isExpanded: Bool) -> LocalizedStringKey { isExpanded ? "Expanded" : "Collapsed" }
}

#Preview("ConceptDisclosure") {
    @Previewable @State var isOpen = true
    @Previewable @State var isRowOpen = false
    VStack(spacing: Space.s4) {
        ConceptDisclosure(title: "Morning check-in", meta: "Done 07:12 · 2", icon: .check, isExpanded: $isOpen) {
            ConceptList {
                ListRow(title: "Meditate", value: "Done · 07:12")
                ListRow(title: "Weight", value: "71.4 kg · 07:05")
            }
        }
        ConceptDisclosure(title: "This week’s distance", meta: "14.1 km", isExpanded: $isRowOpen)
    }
    .padding(Space.gutter)
    .background(Palette.page)
}

#Preview("ConceptDisclosure, dark, large text") {
    ConceptDisclosure(title: "Morning check-in", meta: "Done 07:12 · 2", icon: .check, isExpanded: .constant(false))
        .padding(Space.gutter)
        .background(Palette.page)
        .dynamicTypeSize(.accessibility2)
        .preferredColorScheme(.dark)
}
