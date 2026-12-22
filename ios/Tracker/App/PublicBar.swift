// The way in, on a public page signed out (docs/ios/port/11-screens-home-checkin.md
// §2.15; `src/app/PublicBar.jsx`): Create an account and Sign in, at the foot
// of a phone's page and across the top of an iPad's. Both return to the page.

import SwiftUI
import TrackerKit

struct PublicBar: View {
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        if layout == .phone {
            // Equal halves; stacked where two don't fit (360 points).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.s2) { buttons(.lg, onOneLine: true) }.frame(minWidth: 360 - 2 * Space.gutter)
                VStack(spacing: Space.s2) { buttons(.lg) }
            }
            .padding(.vertical, Space.s3)
            .padding(.horizontal, Space.gutter)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: "Sign in or create an account"))
        } else {
            PageBody {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.s4) {
                        brand
                        Spacer(minLength: 0)
                        HStack(spacing: Space.s2) { buttons(.md, onOneLine: true) }
                    }
                    VStack(alignment: .leading, spacing: Space.s2) {
                        brand
                        buttons(.md)
                    }
                }
            }
            .padding(.vertical, Space.s3)
            .background { Palette.canvas.ignoresSafeArea(edges: .top) }
            .hairline()
        }
    }

    private var brand: some View {
        Button { router.openLanding() } label: {
            HStack(spacing: 10) {
                AppMark()
                Text(verbatim: AppInfo.name).type(.buttonSm, weight: .heavy, face: .display).fixedSize()
            }
            .foregroundStyle(Palette.ink)
            .frame(minHeight: Size.target)
        }
        .buttonStyle(.plain)
    }

    /// - Parameter onOneLine: A half never shrinks below its words.
    @ViewBuilder private func buttons(_ size: ButtonSize, onOneLine: Bool = false) -> some View {
        Button { router.openCreateAccount() } label: { words("Create an account", onOneLine) }
            .buttonStyle(.concept(.secondary, size: size, full: layout == .phone))
        Button { router.openSignIn() } label: { words("Sign in", onOneLine) }
            .buttonStyle(.concept(.primary, size: size, full: layout == .phone))
    }

    /// The phone's halves pad their words by 6, not a button's 22, so that
    /// Create an account keeps to one line from 360 points.
    private func words(_ text: String, _ onOneLine: Bool) -> some View {
        Text(verbatim: text)
            .fixedSize(horizontal: onOneLine, vertical: false)
            .padding(.horizontal, layout == .phone ? 6 - 22 : 0)
    }
}

/// The app's mark: a white dot in its halo on the check-in's ink.
struct AppMark: View {
    var body: some View {
        RoundedRectangle.rounded(Radius.sidebarMark).fill(Palette.checkin)
            .innerRing(Palette.solidRing, in: .rounded(Radius.sidebarMark))
            .overlay {
                Circle().fill(Palette.white).frame(width: 12, height: 12)
                    .background { Circle().fill(Palette.white.opacity(0.22)).padding(-4) }
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)
    }
}
