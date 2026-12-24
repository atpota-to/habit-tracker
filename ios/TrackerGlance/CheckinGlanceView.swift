// The next check-in's face (docs/ios/port/11-screens-home-checkin.md §3.9): the
// check-in Home's hero is about, on the same dark ink, and Start. The Lock
// Screen has its few words alone.

import SwiftUI
import TrackerKit
import WidgetKit

struct CheckinGlanceView: View {
    let reading: GlanceReading<NextCheckinSnapshot>
    let family: WidgetFamily
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        switch reading {
        case .nothing(let words, let path):
            GlanceNothing(words: words, family: family, ink: Palette.checkinInk).widgetURL(GlanceLink.url(path))
        case .ready(let next):
            face(next)
                .dynamicTypeSize(...DynamicTypeSize.largestInWidget)
                .widgetURL(GlanceLink.url(Paths.checkinPath(next.id)))
        }
    }

    @ViewBuilder private func face(_ next: NextCheckinSnapshot) -> some View {
        switch family {
        case .accessoryInline:
            Label { Text(verbatim: "\(next.name) · \(next.line)") } icon: { Image(systemName: "checklist") }.privacySensitive()
        case .accessoryCircular:
            circular(next)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: next.name).type(.rowSm, weight: .heavy).lineLimit(1).widgetAccentable().privacySensitive()
                Text(verbatim: next.line).type(.section).lineLimit(1).minimumScaleFactor(0.6).privacySensitive()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        case .systemMedium:
            HStack(alignment: .bottom, spacing: Space.s4) {
                words(next, .question)
                if let url = GlanceLink.url(Paths.checkinPath(next.id)) {
                    Link(destination: url) { start.frame(minWidth: 118).fixedSize(horizontal: true, vertical: false) }
                        .accessibilityLabel(Text(verbatim: "Start \(next.name)"))
                }
            }
        default:
            VStack(alignment: .leading, spacing: Space.s2) {
                words(next, .subtitle)
                start.frame(maxWidth: .infinity)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func words(_ next: NextCheckinSnapshot, _ role: TypeRole) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: next.name).type(.secondary, weight: .bold).foregroundStyle(Palette.checkinDim).lineLimit(1).minimumScaleFactor(0.8)
                .privacySensitive()
            Text(verbatim: next.line).type(role).foregroundStyle(Palette.checkinInk).lineLimit(2).minimumScaleFactor(0.5).widgetAccentable()
                .privacySensitive()
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    /// White on the ink, or a wash of the system's own colour, where white on
    /// white would say nothing.
    private var start: some View {
        HStack(spacing: 6) {
            Text(verbatim: "Start").type(.buttonSm)
            ConceptIconView(.arrowRight, size: 17, relativeTo: .headline)
        }
        .foregroundStyle(mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.checkinOnInk))
        .lineLimit(1)
        .padding(.horizontal, Space.s3)
        .frame(maxWidth: .infinity, minHeight: 40)
        .background(mode.isSystemColoured ? AnyShapeStyle(.quaternary) : AnyShapeStyle(Palette.checkinOn), in: .rounded(Radius.field))
    }

    /// How many are left of how many, or the time it opens at.
    @ViewBuilder private func circular(_ next: NextCheckinSnapshot) -> some View {
        Group {
            if let time = next.time {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        ConceptIconView(.check, size: 16, scales: false).widgetAccentable()
                        Text(verbatim: time).type(.rowSm, weight: .heavy, face: .display).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(4)
                }
            } else {
                Gauge(value: Double(max(next.total - next.toGo, 0)), in: 0 ... Double(max(next.total, 1))) {
                    EmptyView()
                } currentValueLabel: {
                    Text(verbatim: "\(next.toGo)")
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            }
        }
        .privacySensitive()
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: next.name))
        .accessibilityValue(Text(verbatim: next.line))
    }
}
