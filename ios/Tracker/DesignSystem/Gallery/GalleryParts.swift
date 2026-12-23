// What a gallery page is made of (docs/ios/port/10-design-system.md §11; the
// web's `controls-demo.jsx` and `alexWeek.jsx`). DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

/// What a group is found by when the launch argument names it: its title,
/// whatever the case, spaces or punctuation.
struct GalleryGroupID: Hashable {
    let key: String

    init(_ title: String) {
        key = String(title.lowercased().unicodeScalars.filter(CharacterSet.alphanumerics.contains))
    }
}

/// What a group's example sits on: the web's `surface`, with the environment
/// the real screen would give it.
enum GalleryStage: Equatable {
    /// Straight on the page.
    case open
    case page, canvas, surface, sunken
    /// The check-in's dark hero.
    case checkin
    /// A tracker's solid, as a check-in card.
    case solid(TrackerLabel)
}

/// One titled example, or a few of the same thing. The heading is a heading
/// to VoiceOver, so the rotor walks a page by them.
struct GalleryGroup<Content: View>: View {
    private let title: String
    private let note: String?
    private let stage: GalleryStage
    private let padding: CGFloat
    private let content: Content

    /// - Parameter padding: Round the content on its stage; 0 for a header or
    ///   a panel that reaches the edges.
    init(
        _ title: String, note: String? = nil, on stage: GalleryStage = .open, padding: CGFloat = Space.s4,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.note = note
        self.stage = stage
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            VStack(alignment: .leading, spacing: Space.s1) {
                Text(verbatim: title).type(.section).accessibilityAddTraits(.isHeader)
                if let note { Text(verbatim: note).type(.caption).foregroundStyle(Palette.dim) }
            }
            staged
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .id(GalleryGroupID(title))
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { GalleryWalk.launch?.groups[title] = $0 }
    }

    @ViewBuilder private var staged: some View {
        switch stage {
        case .open: content
        case .page: plate(Palette.page, line: Palette.rule).environment(\.routeHole, .page)
        case .canvas: plate(Palette.canvas, line: Palette.rule).environment(\.routeHole, .canvas)
        case .surface: plate(Palette.surface, line: Palette.rule).environment(\.routeHole, .surface)
        case .sunken: plate(Palette.sunken, line: .clear).environment(\.routeHole, .sunken)
        case .checkin:
            plate(Palette.checkin, line: .clear)
                .foregroundStyle(Palette.checkinInk)
                .surfaceTone(.checkin)
        case .solid(let label):
            plate(label.palette.solid, radius: Radius.checkinCard, line: .clear)
                .solidRing(in: .rounded(Radius.checkinCard))
                .foregroundStyle(label.palette.onSolid)
                .surfaceTone(.solid)
                .trackerLabel(label)
        }
    }

    private func plate(_ fill: Color, radius: CGFloat = Radius.card, line: Color) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill, in: .rounded(radius))
            .innerRing(line, in: .rounded(radius))
    }
}

/// A small line under an example.
struct GalleryNote: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.caption).foregroundStyle(Palette.dim)
    }
}

/// Examples side by side, as many as fit: fewer as the text grows, so a word is
/// never broken to make room for a neighbour.
struct GalleryGrid<Content: View>: View {
    private let spacing: CGFloat
    private let rowSpacing: CGFloat
    private let alignment: HorizontalAlignment
    private let content: Content
    @ScaledMetric private var column: CGFloat

    /// - Parameter minimum: A column's least width at the default text size.
    init(
        minimum: CGFloat, spacing: CGFloat = Space.s3, rowSpacing: CGFloat? = nil,
        alignment: HorizontalAlignment = .leading, @ViewBuilder content: () -> Content
    ) {
        _column = ScaledMetric(wrappedValue: minimum, relativeTo: .footnote)
        self.spacing = spacing
        self.rowSpacing = rowSpacing ?? spacing
        self.alignment = alignment
        self.content = content()
    }

    var body: some View {
        let cell = Alignment(horizontal: alignment, vertical: .top)
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: column), spacing: spacing, alignment: cell)],
            alignment: alignment, spacing: rowSpacing
        ) { content }
    }
}

/// A page nobody has filled yet: which primitives it is for, by the web
/// section it follows.
struct GalleryUnfilled: View {
    let section: GallerySection
    /// The web's file, `src/ui/gallery/sections/`.
    let web: String
    /// The primitives' files under `DesignSystem/`.
    let primitives: [String]

    var body: some View {
        GalleryGroup(section.title, note: "Not drawn yet. It follows the web’s \(web).", on: .surface) {
            VStack(alignment: .leading, spacing: Space.s2) {
                ForEach(primitives, id: \.self) { Text(verbatim: $0).type(.body) }
            }
        }
    }
}

/// Alex Rivera's week from the artboards, Monday 12 to Sunday 18 October: what
/// the data, tiles, check-in and social pages draw. Screens read the store.
enum GalleryWeek {
    struct Day: Hashable {
        var short: String
        var long: String
        var today = false
    }

    /// A tracker in a check-in's queue.
    struct Question: Hashable, Identifiable {
        var id: String
        var name: String
        var label: TrackerLabel
        var glyph: GlyphName
    }

    static let letters = ["M", "T", "W", "T", "F", "S", "S"]
    static let longDays = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Today"]

    static let days: [Day] = [
        .init(short: "Mon 12", long: "Monday"),
        .init(short: "Tue 13", long: "Tuesday"),
        .init(short: "Wed 14", long: "Wednesday"),
        .init(short: "Thu 15", long: "Thursday"),
        .init(short: "Fri 16", long: "Friday"),
        .init(short: "Sat 17", long: "Saturday"),
        .init(short: "Today", long: "Today", today: true),
    ]

    static let evening: [Question] = [
        .init(id: "water", name: "Water", label: .slate, glyph: .water),
        .init(id: "stretch", name: "Stretch", label: .moss, glyph: .stretch),
        .init(id: "mood", name: "Mood", label: .plum, glyph: .mood),
        .init(id: "run", name: "Run", label: .brick, glyph: .run),
        .init(id: "strength", name: "Strength", label: .kraft, glyph: .strength),
        .init(id: "garden", name: "Garden log", label: .mustard, glyph: .garden),
    ]

    static let morning: [Question] = [
        .init(id: "meditate", name: "Meditate", label: .moss, glyph: .meditate),
        .init(id: "weight", name: "Weight", label: .grey, glyph: .weight),
    ]

    /// Kilometres run, a day each.
    static let run: [Double?] = [nil, nil, nil, 8.0, nil, 6.1, nil]
    static let mood: [Double?] = [3, 4, 2, 3, 4, 4, nil]
    static let weightMonth: [Double] = [
        72.0, 71.9, 72.0, 71.8, 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.5, 71.4,
    ]
    /// A rating's five answers, 1 to 5.
    static let ratingWords = ["Awful", "Low", "Okay", "Good", "Great"]
}
#endif
