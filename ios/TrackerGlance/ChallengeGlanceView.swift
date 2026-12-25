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
        return ViewThatFits(in: .vertical) {
            card(glance, figures, .rowSm, .caption)
            card(glance, figures, .micro, .nano)
            card(glance, figures, .micro, .nano, lines: 1)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func card(_ glance: ChallengeGlance, _ figures: String, _ role: TypeRole, _ under: TypeRole, lines: Int = 2) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: glance.name).type(role, weight: .heavy).lineLimit(1).widgetAccentable()
            if !figures.isEmpty { GlanceLine(words: figures, roles: [role, .micro]) }
            if !glance.line.isEmpty {
                GlanceLine(words: glance.line, roles: [under, .nano], weight: .semibold, lines: lines).foregroundStyle(.secondary)
            }
        }
    }
}

private struct ChallengeGlanceFace: View {
    let glance: ChallengeGlance
    let isWide: Bool
    @Environment(\.trackerLabel) private var label

    /// "3rd of 6" where there is a board, else your own figure.
    private var headline: String { glance.place ?? glance.figure }

    var body: some View {
        // The name gives up a line before a figure is cut, then the gap does.
        ViewThatFits(in: .vertical) {
            face(nameLines: isWide ? 1 : 2, details)
            face(nameLines: 1, details)
            face(nameLines: 1, Array(details.prefix(1)))
        }
        .foregroundStyle(label.palette.inkDeep)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func face(nameLines: Int, _ details: [String]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: glance.name).type(.secondary, weight: .heavy).foregroundStyle(label.palette.ink).lineLimit(nameLines)
            Spacer(minLength: Space.s1)
            if !headline.isEmpty {
                GlanceLine(words: headline, roles: isWide ? [.tileLG, .subtitle] : [.subtitle, .sheet, .section, .row], lines: 2).widgetAccentable()
            }
            if isWide {
                GlanceLine(words: details.joined(separator: " · "), roles: [.row, .rowSm], weight: .bold, lines: 2)
            } else {
                ForEach(details, id: \.self) { GlanceLine(words: $0, roles: [.caption, .nano], weight: .bold, lines: headline.isEmpty ? 4 : 2) }
            }
        }
    }

    private var details: [String] {
        [glance.place == nil ? "" : glance.figure, glance.line].filter { !$0.isEmpty }
    }
}
