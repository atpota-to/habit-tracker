// The gallery's "Lists and headers" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/13-Lists.jsx`: examples of the primitives in
// `DesignSystem/Lists/`, with Alex Rivera's week (D1, D11, D12, D15, D16, DD3,
// DD5). The page's headers are in `GalleryHeaders`, its avatars, chips and
// states in `GalleryStates`. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryLists: View {
    var body: some View {
        settings
        challenges
        soFar
        GalleryPeople()
        invited
        inspector
        drawnSlots
        density
        sections
        GalleryDisclosures()
        GalleryHeaders()
        GalleryStates()
    }

    private var settings: some View {
        GalleryGroup("Settings rows", note: "50 high; the value dim, the chevron quieter still. The rules either side of a lit row give way.", on: .page) {
            SectionBlock(title: "Settings", headingLevel: 3) {
                ConceptList {
                    ListRow(title: "Check-ins", value: "3", target: .perform {})
                    ListRow(title: "Pause check-ins", value: "Off", target: .perform {})
                    ListRow(title: "New trackers start as", value: "Off your profile", target: .perform {})
                    ListRow(title: "Who can like and reply", value: "People you follow", target: .perform {})
                    ListRow(title: "Show my streak on my profile", value: "Off", target: .perform {})
                    ListRow(title: "Keyboard shortcuts", value: "On", target: .perform {})
                    ListRow(title: "Blocked accounts", value: "2", target: .perform {})
                    ListRow(title: "Your data", value: "Download", target: .perform {})
                }
            }
        }
    }

    private var challenges: some View {
        GalleryGroup("Rows with a subtitle", note: "64 high, a 40 point icon, a ranked value.", on: .page) {
            VStack(spacing: Space.s6) {
                SectionBlock(title: "Your challenges", headingLevel: 3) {
                    ConceptList {
                        ListRow(
                            title: "Autumn kilometres", subtitle: "Most km in October · 13 days left",
                            value: ListRowValue(strong: "3rd", " of 6"), chevron: false, target: .perform {}
                        ) { RowIcon(icon: .trophy, color: .brick) }
                        ListRow(
                            title: "Read every day", subtitle: "20 minutes a day in October",
                            value: ListRowValue(strong: "17", " of 18 days"), chevron: false, target: .perform {}
                        ) { RowIcon(icon: .book, color: .mustard) }
                    }
                }
                SectionBlock(title: "Private groups", headingLevel: 3) {
                    ConceptList {
                        ListRow(title: "Morning run crew", subtitle: "4 members · 268 of 400 km together", target: .perform {}) {
                            RowIcon(icon: .lock, tone: .neutral)
                        }
                        ListRow(title: "Book club", subtitle: "5 members · 3 books this month", target: .perform {}) {
                            RowIcon(icon: .lock, tone: .neutral)
                        }
                    }
                }
            }
        }
    }

    private var soFar: some View {
        GalleryGroup("Static rows and card rows", note: "So far today, then two that lead somewhere, on their own.", on: .page) {
            VStack(spacing: Space.s4) {
                SectionBlock(title: "So far today", headingLevel: 3) {
                    ConceptList {
                        ListRow(title: "Meditate", value: "Done · 07:12") { RowIcon(icon: .meditate, color: .moss, size: .s32) }
                        ListRow(title: "Weight", value: "71.4 kg · 07:05") { RowIcon(icon: .weight, color: .grey, size: .s32) }
                        ListRow(title: "Reading", value: "1h 06m") { RowIcon(icon: .book, color: .mustard, size: .s32) }
                    }
                }
                ListRow(title: "3 people checked in today", target: .perform {}, variant: .card) {
                    AvatarStack(names: ["Mira Okafor", "Jonas Berg", "Sam Lee"])
                }
                ListRow(title: "4 people checked in today", target: .perform {}, variant: .card) // ZZ
                ListRow(title: "5 people checked in today", target: .perform {}, variant: .card) { Avatar(name: "Mira Okafor", size: .s32) } // ZZ
                ListRow(title: "12 badges", target: .perform {}, variant: .card) {
                    HStack(spacing: -Space.s2) {
                        ForEach(Array(zip([TrackerLabel.brick, .moss, .plum], [ConceptIcon.run, .check, .star])), id: \.0) { color, icon in
                            ConceptIconView(icon, size: 17, scales: false)
                                .foregroundStyle(color.palette.onSolid)
                                .frame(width: 32, height: 32)
                                .background(color.palette.solid, in: .circle)
                                .outerRing(Palette.page, width: 2, in: .circle)
                        }
                    }
                }
            }
        }
    }

    private var invited: some View {
        GalleryGroup("A long handle in a rail", note: "In 300 points a handle breaks before one of its dots, and nothing runs under the value.", on: .canvas) {
            ConceptCard(title: "Invited", headingLevel: 3, pad: .list) {
                ConceptList(label: "Invited") {
                    ListRow(title: "Mira Okafor", subtitle: "@miraokafor.bsky.social", value: "Level 14", target: .perform {}) {
                        Avatar(name: "Mira Okafor", size: .s36)
                    }
                    ListRow(title: "Alex Rivera", subtitle: "@alexrivera.bsky.social", value: "Level 9", target: .perform {}) {
                        Avatar(name: "Alex Rivera", size: .s36)
                    }
                    ListRow(title: "@rowanfromthegardenclub.bsky.social", value: "Level 2", target: .perform {}) {
                        Avatar(name: "rowanfromthegardenclub.bsky.social", size: .s36)
                    }
                }
            }
            .frame(maxWidth: 300)
        }
    }

    private var inspector: some View {
        GalleryGroup("Inspector rows", note: "The current row is filled and takes the rules beside it away.", on: .page) {
            ConceptList(label: "Run") {
                ListRow(title: "Asked in", value: "Evening check-in", target: .perform {})
                ListRow(title: "Goal", value: "20 km a week", target: .perform {})
                ListRow(title: "Who can see it", value: "Public", target: .perform {}, current: true)
                ListRow(title: "Thu 15", subtitle: "Hill repeats. Legs gone.", value: "8.0 km", target: .perform {})
            }
        }
    }

    private var drawnSlots: some View {
        GalleryGroup("A row with drawn slots", note: "A subtitle of two lines and a bar, a value of a date: the row’s own type, the caller’s layout.", on: .page) {
            ConceptList(label: "Reading now") {
                ListRow(
                    title: "The Dispossessed", a11yValue: "Ursula K. Le Guin, Page 214 of 387, 12 Oct", target: .perform {}
                ) {
                    RowIcon(icon: .book, color: .mustard)
                } subtitle: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "Ursula K. Le Guin")
                        Text(verbatim: "Page 214 of 387")
                        ProgressBar(value: 214, max: 387, size: .sm).frame(maxWidth: 220).padding(.top, 6)
                    }
                } value: {
                    Text(verbatim: "12 Oct")
                }
                ListRow(title: "Piranesi", a11yValue: "Susanna Clarke, not started", target: .perform {}) {
                    RowIcon(icon: .book, color: .mustard)
                } subtitle: {
                    Text(verbatim: "Susanna Clarke, not started")
                }
            }
            .trackerLabel(.mustard)
        }
    }

    private var density: some View {
        GalleryGroup("Among tracker rows", note: "A challenge in an area, at a tracker row’s 58 points and its name’s weight.", on: .page) {
            ConceptList(label: "Training") {
                ListRow(
                    title: "Autumn kilometres", subtitle: "Most km in October", value: ListRowValue(strong: "3rd", " of 6"),
                    target: .perform {}, density: .tracker
                ) { RowIcon(icon: .trophy, color: .brick, size: .s36) }
                ListRow(title: "Read every day", value: ListRowValue(strong: "17", " of 18 days"), target: .perform {}, density: .tracker) {
                    RowIcon(icon: .trophy, color: .mustard, size: .s36)
                }
            }
        }
    }

    private var sections: some View {
        GalleryGroup("Sections", note: "A heading with an action, or with quieter words.", on: .page) {
            VStack(spacing: Space.s6) {
                SectionBlock(title: "Groups and challenges", headingLevel: 3, action: SectionAction(label: "See all", target: .perform {})) {
                    GalleryNote("The section’s content.").padding(.leading, 6)
                }
                SectionBlock(title: "Evening check-in", headingLevel: 3, meta: "20:30 · 6 to go") {
                    GalleryNote("The section’s content.").padding(.leading, 6)
                }
            }
        }
    }
}

private struct GalleryPeople: View {
    @State private var followed: Set<String> = []

    var body: some View {
        GalleryGroup("A control beside the row", note: "Follow is outside the row, and an element of its own.", on: .page) {
            SectionBlock(title: "You follow them on Bluesky", headingLevel: 3) {
                ConceptList {
                    person("Priya Nair", "Tracks climbing, sleep")
                    person("Ben Ortiz", "Tracks guitar practice")
                }
            }
        }
    }

    private func person(_ name: String, _ subtitle: String) -> some View {
        let isFollowed = followed.contains(name)
        return ListRow(title: name, subtitle: subtitle, target: .perform {}) {
            Avatar(name: name, size: .s36)
        } trailing: {
            Button(isFollowed ? "Following" : "Follow") {
                if isFollowed { followed.remove(name) } else { followed.insert(name) }
            }
            .buttonStyle(.concept(.secondary, size: .sm))
            .accessibilityAddTraits(isFollowed ? [.isToggle, .isSelected] : .isToggle)
        }
    }
}

private struct GalleryDisclosures: View {
    @State private var isMorningOpen = true
    @State private var isMetricOpen = false

    var body: some View {
        GalleryGroup("Disclosure", note: "A group folded into one row, and the row alone with its buttons beside it.", on: .page) {
            VStack(spacing: Space.s4) {
                ConceptDisclosure(title: "Morning check-in", meta: "Done 07:12 · 2", icon: .check, headingLevel: 3, isExpanded: $isMorningOpen) {
                    ConceptList {
                        ListRow(title: "Meditate", value: "Done · 07:12")
                        ListRow(title: "Weight", value: "71.4 kg · 07:05")
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: Space.s2) {
                        ConceptDisclosure(title: "This week’s distance", meta: "14.1 km", headingLevel: 3, isExpanded: $isMetricOpen)
                        IconButton(label: "Move up", icon: .minus) {}.disabled(true)
                        IconButton(label: "Move down", icon: .plus) {}
                    }
                    if isMetricOpen { GalleryNote("The metric’s settings, drawn by the screen.").padding(.leading, 6) }
                }
            }
        }
    }
}
#endif
