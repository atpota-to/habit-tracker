// What the widgets share (docs/ios/port/21-appintents-siri.md §10): how a tap
// finds its way into the app, what a widget says when it has nothing, and how
// the app's colours give way when the system draws a widget in its own.
//
// Everything here takes the widget's family as a parameter, because the
// environment's can't be set: the app's tests draw each one that way.

import SwiftUI
import TrackerKit
import WidgetKit

enum GlanceLink {
    /// A page of the app. The system hands a widget's URL to its own app
    /// whatever the scheme, and the app reads the path alone.
    static func url(_ path: String) -> URL? { URL(string: "tracker://widget\(path)") }
}

extension WidgetRenderingMode {
    /// The system draws in one or two colours of its own (a tinted or a clear
    /// Home Screen, the Lock Screen), so nothing may be said by a fill alone.
    var isSystemColoured: Bool { self != .fullColor }
}

extension WidgetFamily {
    /// The Lock Screen's.
    var isAccessory: Bool {
        switch self {
        case .accessoryCircular, .accessoryRectangular, .accessoryInline: true
        default: false
        }
    }
}

extension DynamicTypeSize {
    /// A widget never grows, so past here its words would only be cut.
    static let largestInWidget = DynamicTypeSize.xxxLarge
}

/// Words on one line at the largest of `roles` they fit at, or over `lines` of
/// them at the smallest. The sizes are tried in turn, as `PartFigure` tries
/// them: a `minimumScaleFactor` with an exact line height cuts words short
/// where the height is what runs out, as it does in a widget.
struct GlanceLine: View {
    let words: String
    let roles: [TypeRole]
    var weight: ConceptWeight?
    var lines = 1

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach(Array(roles.enumerated()), id: \.offset) { text($1).lineLimit(1).fixedSize() }
            if let last = roles.last { text(last).lineLimit(lines).fixedSize(horizontal: false, vertical: true) }
        }
    }

    private func text(_ role: TypeRole) -> some View { Text(verbatim: words).type(role, weight: weight) }
}

/// Why there is nothing to draw.
struct GlanceNothing: View {
    let words: String
    let family: WidgetFamily
    var ink = Palette.ink2

    var body: some View {
        switch family {
        case .accessoryInline:
            Text(verbatim: words)
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                ConceptIconView(.check, size: 24, scales: false)
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: words))
        default:
            ViewThatFits(in: .vertical) {
                if !family.isAccessory { Text(verbatim: words).type(.row, weight: .semibold) }
                Text(verbatim: words).type(.caption, weight: .semibold)
            }
            .foregroundStyle(ink)
            .dynamicTypeSize(...DynamicTypeSize.largestInWidget)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: family.isAccessory ? .leading : .topLeading)
        }
    }
}

/// A tracker's box: a check to tick, or the emoji of one that is opened
/// (D-37; `.glyph` is a line icon, for what is not a tracker).
struct GlanceBox: View {
    enum Mark: Equatable { case check(Bool), glyph(ConceptIcon), emoji(String) }

    let mark: Mark
    @Environment(\.trackerLabel) private var label
    @Environment(\.widgetRenderingMode) private var mode
    @ScaledMetric(relativeTo: .subheadline) private var scaledSide: CGFloat = 20
    /// Four of them still stand apart in a widget at the largest text.
    private var side: CGFloat { min(scaledSide, 23) }

    var body: some View {
        let shape = RoundedRectangle.rounded(Radius.kbd)
        Group {
            switch mark {
            case .check(true) where mode.isSystemColoured:
                // One colour: the tick is cut out of the box.
                shape.overlay { ConceptIconView(.check, size: side * 0.64, scales: false).blendMode(.destinationOut) }.compositingGroup()
            case .check(true):
                shape.fill(label.palette.solid).solidRing(in: shape)
                    .overlay { ConceptIconView(.check, size: side * 0.64, scales: false).foregroundStyle(label.palette.onSolid) }
            case .check(false):
                shape.strokeBorder(mode.isSystemColoured ? AnyShapeStyle(.secondary) : AnyShapeStyle(Palette.lineField), lineWidth: 1.5)
            case .glyph(let icon):
                shape.fill(mode.isSystemColoured ? AnyShapeStyle(.quaternary) : AnyShapeStyle(label.palette.tint))
                    .overlay { ConceptIconView(icon, size: side * 0.72, scales: false).foregroundStyle(mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(label.palette.ink)) }
            case .emoji(let emoji):
                // The emoji's box is the glyph's: 1.2 times its font size.
                shape.fill(mode.isSystemColoured ? AnyShapeStyle(.quaternary) : AnyShapeStyle(label.palette.tint))
                    .overlay { picture(emoji).privacySensitive() }
            }
        }
        .frame(width: side, height: side)
        .widgetAccentable()
        .accessibilityHidden(true)
    }

    /// In the system's one colour a picture is only its outline, so what is
    /// light in it is drawn more solid than what is dark: a book keeps its
    /// pages, a face its eyes, and a black heart is still there.
    @ViewBuilder private func picture(_ emoji: String) -> some View {
        let drawn = EmojiView(emoji, size: side * 0.6, scales: false)
        if mode.isSystemColoured {
            drawn.opacity(0.3).overlay { drawn.contrast(1.8).luminanceToAlpha() }
        } else {
            drawn
        }
    }
}
