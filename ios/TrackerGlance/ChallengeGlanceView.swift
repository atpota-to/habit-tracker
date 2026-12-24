// Where you stand in a challenge (docs/ios/port/13-screens-social-you.md §18):
// your place, your figure and what the next one is away, in the challenge's
// colour. Nobody else on it is ever named.

import SwiftUI
import TrackerKit
import WidgetKit

struct ChallengeGlanceView: View {
    let reading: GlanceReading<ChallengeGlance>
    let family: WidgetFamily

    var body: some View {
        switch reading {
        case .nothing(let words, let path):
            GlanceNothing(words: words, family: family).widgetURL(GlanceLink.url(path))
        case .ready(let glance):
            Group {
                if family == .accessoryRectangular { rectangular(glance) } else { home(glance) }
            }
            .privacySensitive()
            .dynamicTypeSize(...DynamicTypeSize.largestInWidget)
            .accessibilityElement(children: .combine)
            .trackerLabel(glance.labelID)
            .widgetURL(GlanceLink.url(Paths.challengePath(glance.id)))
        }
    }

    private func home(_ glance: ChallengeGlance) -> some View {
        ChallengeGlanceFace(glance: glance, isWide: family != .systemSmall)
    }

    private func rectangular(_ glance: ChallengeGlance) -> some View {
        let figures = [glance.place, glance.figure].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: glance.name).type(.rowSm, weight: .heavy).lineLimit(1).widgetAccentable()
            if !figures.isEmpty { Text(verbatim: figures).type(.rowSm).lineLimit(1).minimumScaleFactor(0.7) }
            if !glance.line.isEmpty {
                Text(verbatim: glance.line).type(.caption, weight: .semibold).foregroundStyle(.secondary).lineLimit(figures.isEmpty ? 2 : 1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct ChallengeGlanceFace: View {
    let glance: ChallengeGlance
    let isWide: Bool
    @Environment(\.trackerLabel) private var label

    /// "3rd of 6" where there is a board, else your own figure.
    private var headline: String { glance.place ?? glance.figure }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: glance.name).type(.secondary, weight: .heavy).foregroundStyle(label.palette.ink).lineLimit(isWide ? 1 : 2)
                .minimumScaleFactor(0.8)
            Spacer(minLength: Space.s1)
            if !headline.isEmpty {
                Text(verbatim: headline).type(isWide ? .tileLG : .subtitle).lineLimit(isWide ? 1 : 2).minimumScaleFactor(0.5).widgetAccentable()
            }
            if isWide {
                Text(verbatim: details.joined(separator: " · ")).type(.row, weight: .bold).lineLimit(2).minimumScaleFactor(0.7)
            } else {
                ForEach(details, id: \.self) { Text(verbatim: $0).type(.caption, weight: .bold).lineLimit(headline.isEmpty ? 4 : 2).minimumScaleFactor(0.8) }
            }
        }
        .foregroundStyle(label.palette.inkDeep)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var details: [String] {
        [glance.place == nil ? "" : glance.figure, glance.line].filter { !$0.isEmpty }
    }
}
