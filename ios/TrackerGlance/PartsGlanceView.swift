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
    static let largestInWidget = DynamicTypeSize.accessibility2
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
                ConceptIconView(.check, size: 24)
            }
            .accessibilityElement()
            .accessibilityLabel(Text(verbatim: words))
        default:
            Text(verbatim: words)
                .type(family.isAccessory ? .caption : .row, weight: .semibold)
                .minimumScaleFactor(0.7)
                .foregroundStyle(ink)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: family.isAccessory ? .leading : .topLeading)
        }
    }
}

/// A tracker's box: a check to tick, or the glyph of one that is opened.
struct GlanceBox: View {
    enum Mark: Equatable { case check(Bool), glyph(ConceptIcon) }

    let mark: Mark
    @Environment(\.trackerLabel) private var label
    @Environment(\.widgetRenderingMode) private var mode
    @ScaledMetric(relativeTo: .subheadline) private var side: CGFloat = 22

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
            }
        }
        .frame(width: side, height: side)
        .widgetAccentable()
        .accessibilityHidden(true)
    }
}
