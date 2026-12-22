// The layout half of the gallery's "Shell" page (docs/ios/port/
// 10-design-system.md §11), after the web's
// `src/ui/gallery/sections/24-Shell.jsx`: examples of the primitives in
// `DesignSystem/Layout/`. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryLayout: View {
    var body: some View {
        pageLayout
        cards
        board
        inspector
        GalleryScrollEdges()
    }

    private var pageLayout: some View {
        GalleryGroup("Page layout", note: "PageBody pads and centres the page; PageColumns puts a growing main column beside a 300 point rail, which goes under it where there is no room.", on: .canvas, padding: 0) {
            PageBody {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: "Sunday 18 October").type(.secondary).foregroundStyle(Palette.dim)
                    Text(verbatim: "Good evening").type(.title).padding(.bottom, Space.s4)
                }
                PageColumns {
                    MainColumn {
                        ConceptCard(
                            title: "This week", headingLevel: 3,
                            action: SectionAction(label: "All trackers", target: .perform {}), pad: .lg
                        ) { rows(["Run", "Water", "Stretch"]) }
                    }
                    Rail(label: "Friends and challenges") {
                        ConceptCard(
                            title: "Friends today", headingLevel: 3,
                            action: SectionAction(label: "See all", target: .perform {}), pad: .list
                        ) { rows(["Mira Okafor", "Sam Lindqvist"]) }
                        ConceptCard(title: "Autumn kilometres", headingLevel: 3, tone: .tint(.brick)) {
                            Text(verbatim: "3rd of 6").type(.row)
                        }
                    }
                }
            }
            .padding(.vertical, Space.s6)
        }
    }

    private func rows(_ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(names, id: \.self) { name in
                Text(verbatim: name).type(.row)
                    .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
                    .hairline(.top)
            }
        }
    }

    private var cards: some View {
        GalleryGroup("Cards", note: "On the surface with a quiet line, sunken, or on a tracker’s tint.", on: .canvas) {
            VStack(spacing: Space.s3) {
                ConceptCard(title: "Evening check-in", headingLevel: 3, meta: "20:30 · 6 to go") {
                    Text(verbatim: "A meta beside its title.").type(.body)
                }
                ConceptCard(tone: .sunken) { Text(verbatim: "Sunken, with no title.").type(.body) }
                ConceptCard(tone: .tint(.moss)) { Text(verbatim: "On moss.").type(.body) }
                SectionBlock(
                    title: "Groups and challenges", headingLevel: 3,
                    action: SectionAction(label: "See all", target: .perform {})
                ) {
                    Text(verbatim: "A section has no panel of its own.").type(.body).padding(.leading, 6)
                }
            }
        }
    }

    private var board: some View {
        GalleryGroup("Board", note: "Two across on a phone; on an iPad as many as fit at 220. One of these takes two.", on: .page) {
            Board(label: "Tiles") {
                ForEach(Array(GalleryWeek.evening.enumerated()), id: \.element.id) { n, question in
                    VStack(alignment: .leading, spacing: Space.s1) {
                        Text(verbatim: question.name).type(.rowSm, weight: .heavy)
                        if n == 1 { Text(verbatim: "Ten minutes, before the lights go out.").type(.caption) }
                    }
                    .foregroundStyle(question.label.palette.inkDeep)
                    .padding(Space.s4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(question.label.palette.tint, in: .rounded(Radius.card))
                    .boardSpan(n == 2 ? 2 : 1)
                }
            }
        }
    }

    private var inspector: some View {
        GalleryGroup("Inspector", note: "The iPad’s panel for the selected tracker: its foot stays put while the body scrolls.", on: .canvas, padding: 0) {
            HStack(spacing: 0) {
                Spacer(minLength: 0)
                InspectorPanel(
                    title: "Run", headingLevel: 3,
                    icon: { ConceptIconView(.run, size: 26).foregroundStyle(TrackerLabel.brick.palette.ink) },
                    actions: { Button("Edit") {}.buttonStyle(.concept(.secondary, size: .sm)) },
                    onClose: {},
                    foot: {
                        Pick("5 km", size: .lg) {}
                        Button("Log Run") {}.buttonStyle(.concept(.label, size: .md, full: true))
                    }
                ) {
                    rows(GalleryScrollEdges.kinds)
                }
                .trackerLabel(.brick)
            }
            .frame(height: 420)
            .clipShape(.rounded(Radius.card))
        }
    }
}

/// The twelve kinds in boxes that scroll: under a foot, in a panel, and
/// sideways.
private struct GalleryScrollEdges: View {
    static let kinds = [
        "Yes or no", "A count", "An amount", "A rating", "Time spent", "Notes", "A form", "A workout", "A project",
        "A game", "Books", "Films",
    ]
    @State private var step = 1

    var body: some View {
        GalleryGroup("Scroll edges", note: "Content never stops at a hard cut. A bar the page runs on under (ScrollFoot) fades from its top edge in its own background. A box that scrolls itself (scrollEdges) fades at whichever edge hides more. Neither shows while a hardware keyboard is connected.") {
            GalleryGrid(minimum: 300, spacing: Space.s4, rowSpacing: Space.s6) {
                example("A flow’s foot (New tracker, first run)") {
                    flow(hint: step) {
                        Button("Next") { step += 1 }.buttonStyle(.concept(.primary, full: true))
                    }
                }
                example("A sticky Save: the fade alone") {
                    flow(hint: nil) { Button("Save") {}.buttonStyle(.concept(.primary, full: true)) }
                }
                example("A panel that scrolls (a sheet’s body, the inspector)") {
                    ScrollView {
                        lines.padding(.horizontal, Space.s4)
                    }
                    .scrollEdges()
                    .frame(height: 220)
                    .background(Palette.surface, in: .rounded(Radius.card))
                    .innerRing(Palette.rule, in: .rounded(Radius.card))
                }
                example("A row that scrolls sideways (groups, the ledger, a scorecard)") {
                    ScrollView(.horizontal) {
                        HStack(spacing: Space.s2) {
                            ForEach(Self.kinds, id: \.self) { kind in
                                Text(verbatim: kind).type(.rowSm)
                                    .padding(.horizontal, Space.s4)
                                    .frame(minHeight: 72)
                                    .background(Palette.fill, in: .rounded(Radius.button))
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollEdges(.horizontal)
                }
            }
        }
    }

    private func example(_ caption: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            GalleryNote(caption)
            content()
        }
    }

    private func flow(hint: AnyHashable?, @ViewBuilder foot: @escaping () -> some View) -> some View {
        ScrollView {
            lines.padding(.horizontal, Space.gutter)
        }
        .scrollFoot(hint: hint) { foot().padding(Space.gutter) }
        .frame(height: 320)
        .background(Palette.page)
        .clipShape(.rounded(Radius.card))
        .innerRing(Palette.rule, in: .rounded(Radius.card))
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Self.kinds, id: \.self) { kind in
                Text(verbatim: kind).type(.row)
                    .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
                    .hairline()
            }
        }
    }
}
#endif
