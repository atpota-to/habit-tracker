// The headers of the gallery's "Lists and headers" page (docs/ios/port/
// 10-design-system.md §11), after the web's
// `src/ui/gallery/sections/13-Lists.jsx`: PageHeader, BackLink, SolidHero and
// SolidPanel. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryHeaders: View {
    var body: some View {
        places
        subPages
        tracker
        challenge
        cold
    }

    private var places: some View {
        GalleryGroup("A tab’s header", note: "A place’s title and up to two buttons, at its foot when there is a line over it.") {
            VStack(spacing: Space.s3) {
                frame {
                    PageHeader(title: "Friends", headingLevel: 3) {
                        IconButton(label: "Find people", icon: .search) {}
                        IconButton(label: "Invite someone from Bluesky", icon: .invite) {}
                    }
                }
                frame {
                    PageHeader(title: "Good evening", kicker: "Sunday 18 October", headingLevel: 3) {
                        Button("Log") {}.buttonStyle(.concept(.secondary, size: .sm, pill: true, icon: .plus))
                        IconButton(label: "Notifications, 2 new", icon: .bell, badge: true) {}
                    }
                }
                frame {
                    PageHeader(title: "Trackers", headingLevel: 3) {
                        IconButton(label: "Search trackers", icon: .search) {}
                        Button("New") {}.buttonStyle(.concept(.primary, size: .sm, pill: true, icon: .plus))
                    }
                }
            }
        }
    }

    private var subPages: some View {
        GalleryGroup("A sub-page’s header", note: "The way back over a smaller title. The last is a shared link opened cold, whose way on is the landing.") {
            VStack(spacing: Space.s3) {
                frame {
                    PageHeader(title: "Groups and challenges", back: BackTarget(label: "Friends", target: .perform {}), headingLevel: 3)
                }
                frame {
                    PageHeader(
                        title: "Mira Okafor", back: BackTarget(label: "Friends", target: .perform {}),
                        description: "@miraokafor.bsky.social", headingLevel: 3
                    ) { IconButton(label: "More: block or report", icon: .dots, variant: .bare) {} }
                }
                frame {
                    PageHeader(
                        title: "When should we check in?", back: BackTarget(label: "Back", target: .perform {}, plain: true),
                        headingLevel: 3)
                }
                frame {
                    PageHeader(
                        title: "Mira Okafor", back: BackTarget(label: A11yText.whatIsLabel(), target: .perform {}, link: true),
                        description: "@miraokafor.bsky.social", headingLevel: 3
                    ) { IconButton(label: "Share profile", icon: .share, variant: .bare) {} }
                }
            }
        }
    }

    private var tracker: some View {
        GalleryGroup("SolidHero: a tracker’s page", note: "The figure and an on-solid bar with today’s pace on it; the body rises over the band.") {
            frame {
                VStack(spacing: 0) {
                    SolidHero(
                        color: .brick, back: BackTarget(label: "Trackers", target: .perform {}), icon: .run, title: "Run",
                        headingLevel: 3, figureLabel: DesignStrings.thisWeek, value: "14.1", unit: "of 20 km",
                        progress: (value: 14.1, max: 20, mark: 0.86), note: "5.9 km to go this week."
                    ) { Button("Edit") {}.buttonStyle(.concept(.text, size: .sm)) }
                    panel("October", meta: "47.6 km · 7 runs")
                }
            }
        }
    }

    private var challenge: some View {
        GalleryGroup("SolidHero: a challenge", note: "An eyebrow with its globe, the rank as the figure, two lines at its foot.") {
            frame {
                VStack(spacing: 0) {
                    SolidHero(
                        color: .brick, back: BackTarget(label: "Groups and challenges", target: .perform {}),
                        eyebrow: "Public challenge · 6 people", eyebrowIcon: .globe, title: "Autumn kilometres",
                        headingLevel: 3, description: "Most km in October. Ends Saturday 31 October.", value: "3rd",
                        aside: SolidHeroAside(strong: "47.6 km", text: "4.4 km to 2nd")
                    ) {
                        IconButton(label: "Share this challenge", icon: .share, variant: .bare) {}
                        IconButton(label: "More: hide my rank, leave the challenge", icon: .dots, variant: .bare) {}
                    }
                    panel("Standings")
                }
            }
        }
    }

    private var cold: some View {
        GalleryGroup("SolidHero: a shared link opened cold", note: "No way back to draw, so the slot holds the way to the landing, on the title’s edge.") {
            frame {
                VStack(spacing: 0) {
                    SolidHero(
                        color: .plum, back: BackTarget(label: A11yText.whatIsLabel(), target: .perform {}, link: true),
                        eyebrow: "Public challenge · 5 people", eyebrowIcon: .globe, title: "Sunday long runs",
                        headingLevel: 3, description: "A long run every Sunday. Ends Sunday 29 November."
                    ) { IconButton(label: "Share this challenge", icon: .share, variant: .bare) {} }
                    panel("Standings")
                }
            }
        }
    }

    private func panel(_ title: String, meta: String? = nil) -> some View {
        SolidPanel {
            SectionBlock(title: title, headingLevel: 4, meta: meta) {
                LoadingRegion { SkeletonText() }.padding(.leading, 6).padding(.bottom, Space.s5)
            }
        }
    }

    /// The page the header is the top of.
    private func frame(@ViewBuilder _ content: () -> some View) -> some View {
        GalleryPageFrame(content: content)
    }
}

/// A piece of a page, its corners cut, so a header stands at its own edges.
private struct GalleryPageFrame<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.card)
        content
            .padding(.bottom, Space.s4)
            .padding(layout == .desktop ? Space.s4 : 0)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(layout == .desktop ? Palette.canvas : Palette.page)
            .clipShape(shape)
            .innerRing(Palette.line, in: shape)
    }
}
#endif
