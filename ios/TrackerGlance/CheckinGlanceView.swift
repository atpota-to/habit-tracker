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
            Label {
                ViewThatFits(in: .horizontal) {
                    Text(verbatim: "\(next.name) · \(next.line)")
                    if let time = next.time { Text(verbatim: "\(next.name) · \(time)") }
                    Text(verbatim: next.line)
                }
            } icon: {
                Image(systemName: "checklist")
            }
            .privacySensitive()
        case .accessoryCircular:
            circular(next)
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: next.name).type(.rowSm, weight: .heavy).lineLimit(1).widgetAccentable().privacySensitive()
                GlanceLine(words: next.line, roles: [.section, .row, .caption]).privacySensitive()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        case .systemMedium:
            home(next, .systemMedium)
        default:
            home(next, .systemSmall).accessibilityElement(children: .combine)
        }
    }

    /// The words, stepping down until they stand clear of Start.
    private func home(_ next: NextCheckinSnapshot, _ family: WidgetFamily) -> some View {
        ViewThatFits(in: .vertical) {
            home(next, opens: family == .systemMedium, family == .systemMedium ? [.question, .title, .subtitle] : [.subtitle, .sheet, .section], lines: 2)
            home(next, opens: family == .systemMedium, [.subtitle, .section, .row, .secondary], lines: 2)
            home(next, opens: family == .systemMedium, [.section, .row, .secondary, .micro], lines: 1)
        }
    }

    private func home(_ next: NextCheckinSnapshot, opens: Bool, _ roles: [TypeRole], lines: Int) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            words(next, roles, lines: lines)
            if opens, let url = GlanceLink.url(Paths.checkinPath(next.id)) {
                Link(destination: url) { start }.accessibilityLabel(Text(verbatim: "Start \(next.name)"))
            } else {
                start
            }
        }
    }

    private func words(_ next: NextCheckinSnapshot, _ roles: [TypeRole], lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            GlanceLine(words: next.name, roles: [.secondary, .micro], weight: .bold).foregroundStyle(Palette.checkinDim).privacySensitive()
            GlanceLine(words: next.line, roles: roles, lines: lines).foregroundStyle(Palette.checkinInk).widgetAccentable().privacySensitive()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    /// White on the ink, or a wash of the system's own colour, where white on
    /// white would say nothing.
    private var start: some View {
        HStack(spacing: 6) {
            Text(verbatim: "Start").type(.buttonSm).fixedSize()
            ConceptIconView(.arrowRight, size: 17, relativeTo: .headline)
        }
        .foregroundStyle(mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(Palette.checkinOnInk))
        .padding(.horizontal, Space.s2)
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
