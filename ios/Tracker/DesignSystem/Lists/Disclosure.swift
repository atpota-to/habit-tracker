// A group that folds into one row: "Morning check-in · Done 07:12 · 2"
// (docs/ios/port/10-design-system.md §9.6; the web's `Disclosure.jsx`).

import SwiftUI
import TrackerKit

struct ConceptDisclosure<Content: View>: View {
    private let title: String
    private let meta: String?
    private let icon: ConceptIcon?
    private let headingLevel: Int
    @Binding private var isExpanded: Bool
    private let content: Content

    /// - Parameters:
    ///   - meta: Quieter words at the row's end.
    ///   - content: Built only while the row is open.
    init(
        title: String, meta: String? = nil, icon: ConceptIcon? = nil, headingLevel: Int = 2, isExpanded: Binding<Bool>,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.meta = meta
        self.icon = icon
        self.headingLevel = headingLevel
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
            DisclosureWords(title: title, meta: meta, icon: icon, isExpanded: isExpanded)
        }
        .buttonStyle(DisclosureStyle())
        .accessibilityLabel(Text(verbatim: [title, meta].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityValue(ExpandedWords.of(isExpanded))
        .heading(headingLevel)
    }
}

extension ConceptDisclosure where Content == DisclosureGap {
    /// The row alone, for a caller that draws what it opens itself, after
    /// controls of its own beside the row. It leaves the same room under it.
    init(title: String, meta: String? = nil, icon: ConceptIcon? = nil, headingLevel: Int = 2, isExpanded: Binding<Bool>) {
        self.init(title: title, meta: meta, icon: icon, headingLevel: headingLevel, isExpanded: isExpanded) {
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
            layout {
                Text(verbatim: title).type(.rowSm, weight: .heavy)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let meta {
                    Text(verbatim: meta).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                        .multilineTextAlignment(.leading)
                        .layoutPriority(1)
                }
            }
            ConceptIconView(.chevronDown, size: 16, relativeTo: .subheadline)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                .animation(Motion.quick.unless(reduceMotion), value: isExpanded)
        }
    }
}

private struct DisclosureStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Drawing(label: configuration.label, isPressed: configuration.isPressed)
    }

    private struct Drawing<Label: View>: View {
        let label: Label
        let isPressed: Bool
        @State private var isHovered = false

        var body: some View {
            let shape: RoundedRectangle = .rounded(Radius.field)
            label
                .padding(.vertical, Space.s1)
                .padding(.leading, 14)
                .padding(.trailing, Space.s3)
                .frame(maxWidth: .infinity, minHeight: Size.disclosureRowH)
                .background(isHovered ? Palette.fill : Palette.sunken, in: shape)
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
