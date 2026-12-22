// The legal pages, quietly at the end of the landing (docs/ios/port/
// 11-screens-home-checkin.md §10.1; `Landing.jsx`'s foot): each opens the web's
// page in Safari's sheet.

import SwiftUI
import TrackerKit

struct LegalLinks: View {
    /// A build may have no address for one: it is left out.
    let config: AppConfig
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let pages = LegalPage.allCases.filter { $0.url(config) != nil }
        Group {
            if textSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 0) { ForEach(pages, id: \.self, content: link) }
            } else {
                HStack(spacing: Space.s2) {
                    ForEach(pages, id: \.self) { page in
                        if page != pages.first { Text(verbatim: "·").accessibilityHidden(true) }
                        link(page)
                    }
                }
            }
        }
        .type(.caption, weight: .semibold)
        .foregroundStyle(Palette.dim)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "Legal"))
    }

    private func link(_ page: LegalPage) -> some View {
        Button { router.openLegal(page) } label: {
            Text(verbatim: page.title).underline().frame(minHeight: Size.target).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityRemoveTraits(.isButton)
        .accessibilityAddTraits(.isLink)
    }
}
