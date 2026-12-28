// Every icon the app draws (docs/ios/port/10-design-system.md §7;
// `src/ui/icons.jsx`). A tracker's glyph is the web's own drawing, exported
// into the asset catalogue by `ios/Tools/export-icons.mjs`; everything else is
// an SF Symbol, which brings Bold Text and the platform's look with it. An icon
// is always decorative: the control it sits in says the name.
//
// A tracker's own mark is its emoji (D-37), drawn by `EmojiView` below; the
// glyph drawings are kept for what is not a tracker (New tracker's kinds, a
// cover with no picture).

import SwiftUI
import TrackerKit

nonisolated enum ConceptIcon: String, Sendable, CaseIterable {
    // A tracker's glyphs: `GlyphName`'s cases, by the same names.
    case run, water, mood, stretch, strength, garden, book, meditate, weight, sleep, trophy
    case yesNo, count, amount, rating, time, notes, form, project, film, plug

    // Everything else.
    case check, dash, plus, minus, close, arrowRight, external, chevronLeft, chevronRight, chevronDown,
         dots, search, invite, bell, share, globe, eyeOff, lock, pencil, edit, noteDoc, alert,
         calendar, bubble, heart, heartFilled, flag, block, leave, people, star, offline, play, stop
    /// Apple Health, never drawn with its own icon (25 §2.4).
    case health, iphone, ipad

    /// The icon of a tracker's glyph (`TrackerGlyph.name(for:kind:)`).
    init(_ glyph: GlyphName) {
        // Every glyph has a case of its name: ConceptIconTests.
        self = ConceptIcon(rawValue: glyph.rawValue) ?? .amount
    }

    /// The SF Symbol of a UI icon; `nil` for a tracker's glyph.
    var symbolName: String? {
        switch self {
        case .run, .water, .mood, .stretch, .strength, .garden, .book, .meditate, .weight, .sleep, .trophy,
             .yesNo, .count, .amount, .rating, .time, .notes, .form, .project, .film, .plug: nil
        case .check: "checkmark"
        case .dash, .minus: "minus"
        case .plus: "plus"
        case .close: "xmark"
        case .arrowRight: "arrow.right"
        // Out of the app: the web turns its arrow.
        case .external: "arrow.up.right"
        case .chevronLeft: "chevron.left"
        case .chevronRight: "chevron.right"
        case .chevronDown: "chevron.down"
        case .dots: "ellipsis"
        case .search: "magnifyingglass"
        case .invite: "person.badge.plus"
        case .bell: "bell"
        case .share: "square.and.arrow.up"
        case .globe: "globe"
        case .eyeOff: "eye.slash"
        case .lock: "lock"
        case .pencil: "pencil"
        case .edit: "square.and.pencil"
        case .noteDoc: "doc.text"
        case .alert: "exclamationmark.circle"
        case .calendar: "calendar"
        case .bubble: "bubble.left"
        case .heart: "heart"
        case .heartFilled: "heart.fill"
        case .flag: "flag"
        case .block: "nosign"
        case .leave: "rectangle.portrait.and.arrow.right"
        case .people: "person.2"
        case .star: "star"
        case .offline: "wifi.slash"
        case .play: "play.fill"
        case .stop: "stop.fill"
        case .health: "heart.text.square"
        case .iphone: "iphone"
        case .ipad: "ipad"
        }
    }

    /// The image set of a tracker's glyph; `nil` for a UI icon.
    var assetName: String? { symbolName == nil ? "Icon-\(rawValue)" : nil }

    /// The bare image, for a place that takes an `Image` (a menu's item, a
    /// tab). A view draws a `ConceptIconView`, which sizes it.
    var image: Image {
        if let symbolName { Image(systemName: symbolName) } else { Image("Icon-\(rawValue)") }
    }

    /// A symbol's point size as a share of the box it is drawn in, measured so
    /// that it covers what the web's drawing covers of its 24-pixel grid.
    var symbolShare: CGFloat {
        switch self {
        case .plus, .minus, .lock, .pencil: 0.84
        case .globe, .alert, .block: 0.8
        case .eyeOff, .people, .leave, .bubble, .star, .edit: 0.66
        default: 0.74
        }
    }

    /// The symbol weight nearest the stroke the web draws this icon with.
    var weight: Font.Weight {
        switch self {
        case .check: .bold
        case .dash, .plus, .minus, .close, .arrowRight, .external, .chevronLeft, .chevronRight, .chevronDown, .dots: .semibold
        default: .medium
        }
    }
}

/// An icon in a square box the web's size, growing with the text round it. It
/// takes the foreground style, and VoiceOver skips it.
///
///     ConceptIconView(.search)
///     ConceptIconView(ConceptIcon(glyph), size: 22)
struct ConceptIconView: View {
    private let icon: ConceptIcon
    private let size: CGFloat
    private let weight: Font.Weight?
    private let scales: Bool
    @ScaledMetric private var scaledSize: CGFloat

    /// - Parameters:
    ///   - size: The box, in points at the default text size. The web's `size`.
    ///   - style: The text style it grows with: that of the words beside it.
    ///   - weight: Another weight for a symbol, where the web passes a
    ///     `strokeWidth`. A tracker's glyph has one stroke.
    ///   - scales: `false` in a tile or a circle that never grows.
    init(
        _ icon: ConceptIcon, size: CGFloat = Size.icon, relativeTo style: Font.TextStyle = .body,
        weight: Font.Weight? = nil, scales: Bool = true
    ) {
        self.icon = icon
        self.size = size
        self.weight = weight
        self.scales = scales
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    var body: some View {
        let box = scales ? scaledSize : size
        Group {
            if icon.symbolName != nil {
                icon.image
                    .font(.system(size: box * icon.symbolShare, weight: weight ?? icon.weight))
                    .symbolRenderingMode(.monochrome)
            } else {
                icon.image.resizable().renderingMode(.template)
            }
        }
        .frame(width: box, height: box)
        .accessibilityHidden(true)
    }
}

/// An emoji drawn as a picture (`src/ui/Emoji.jsx`): the system's colour
/// emoji at a font size, centred in a square 1.2 times that size, since an
/// emoji's own width differs from one to the next.
struct EmojiView: View {
    private let emoji: String
    private let size: CGFloat
    private let scales: Bool
    private let spoken: Bool
    @ScaledMetric private var scaledSize: CGFloat

    /// The box's side for a font size.
    nonisolated static func box(_ size: CGFloat) -> CGFloat { size * 1.2 }

    /// - Parameters:
    ///   - size: The font size, in points at the default text size.
    ///   - style: The text style it grows with: that of the words beside it.
    ///   - scales: `false` in a tile or a circle that never grows.
    ///   - spoken: Leave it to VoiceOver, by its own name: a picker's cell,
    ///     whose button has no other words.
    init(
        _ emoji: String, size: CGFloat = Size.icon, relativeTo style: Font.TextStyle = .body, scales: Bool = true,
        spoken: Bool = false
    ) {
        self.emoji = emoji
        self.size = size
        self.scales = scales
        self.spoken = spoken
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    var body: some View {
        let font = scales ? scaledSize : size
        Text(verbatim: emoji)
            .font(.system(size: font))
            .lineLimit(1)
            .fixedSize()
            .frame(width: Self.box(font), height: Self.box(font))
            .accessibilityHidden(!spoken)
    }
}

#Preview("Icons") {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: Space.s3) {
        ForEach(ConceptIcon.allCases, id: \.self) { ConceptIconView($0, size: 24) }
    }
    .padding()
    .foregroundStyle(Palette.ink)
}
