// The gallery's "Actions" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/10-Actions.jsx`: examples of the primitives in
// `DesignSystem/Actions/` and `DesignSystem/Foundations/`. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryActions: View {
    var body: some View {
        flowFoot
        onATrackersColour
        everyLabel
        sizes
        headerButtons
        states
        onTheCanvas
        onTheCheckin
        onACheckinCard
        onAMustardCard
        quickPicks
        iconButtons
        GalleryJustDone()
        GalleryLinks()
    }

    private var flowFoot: some View {
        GalleryGroup("Flow foot", note: "One primary to a screen; the secondary sits on its left at its own width. A primary can carry a second line.", on: .page) {
            VStack(spacing: Space.s3) {
                row {
                    button("Back", .secondary)
                    button("Next", .primary, full: true)
                }
                row {
                    button("Cancel", .secondary)
                    button("Join", .primary, full: true)
                }
                button("Start something together", .primary, full: true)
                row {
                    button("Later", .secondary)
                    Button {} label: { ButtonLabel("First check-in", sub: "4 questions, about a minute") }
                        .buttonStyle(.concept(.primary, full: true))
                }
            }
        }
    }

    private var onATrackersColour: some View {
        GalleryGroup("On a tracker’s colour", note: "Log Run, in the tracker’s solid.", on: .page) {
            VStack(spacing: Space.s3) {
                row {
                    button("Cancel", .secondary)
                    button("Log 5.9 km", .label, full: true)
                }
                row {
                    button("Invite", .secondary)
                    button("Log Run", .label, full: true)
                }
                row {
                    Pick("5 km", size: .lg) {}
                    button("Log Run", .label, full: true)
                }
            }
            .trackerLabel(.brick)
        }
    }

    private var everyLabel: some View {
        GalleryGroup("Every label", note: "Mustard carries its outline; every solid gets a ring in dark.", on: .page) {
            VStack(spacing: Space.s2) {
                ForEach(TrackerLabel.allCases, id: \.self) { label in
                    button(Self.words[label] ?? "Log", .label, full: true).trackerLabel(label)
                }
            }
        }
    }

    private static let words: [TrackerLabel: String] = [
        .brick: "Log Run", .slate: "Log Water", .mustard: "Add a note", .moss: "Done", .plum: "Rate it",
        .kraft: "Log Piano", .grey: "Log Weight",
    ]

    private var sizes: some View {
        GalleryGroup("Sizes", note: "56 on a page, 52 in an iPad panel, 44 in a header or a row.", on: .page) {
            VStack(alignment: .leading, spacing: Space.s3) {
                row {
                    button("Next", .primary)
                    button("Back", .secondary)
                    GalleryNote("56")
                }
                row {
                    button("Next", .primary, .md)
                    button("Back", .secondary, .md)
                    GalleryNote("52")
                }
                row {
                    button("Reply", .primary, .sm)
                    button("Follow", .secondary, .sm)
                    button("Join", .label, .sm).trackerLabel(.brick)
                }
                row {
                    button("See all", .text, .sm)
                    button("Arrange", .text, .sm)
                    button("Edit", .text)
                }
            }
        }
    }

    private var headerButtons: some View {
        GalleryGroup("Header buttons", note: "A small pill beside a round icon button.", on: .page) {
            VStack(alignment: .trailing, spacing: Space.s3) {
                row {
                    Button("Log") {}.buttonStyle(.concept(.secondary, size: .sm, pill: true, icon: .plus))
                    IconButton(label: "Notifications, 2 new", icon: .bell, badge: true) {}
                }
                Button("Edit") {}.buttonStyle(.concept(.secondary, size: .sm, pill: true))
                row {
                    IconButton(label: "Search trackers", icon: .search) {}
                    Button("New") {}.buttonStyle(.concept(.primary, size: .sm, pill: true, icon: .plus))
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var states: some View {
        GalleryGroup("States", note: "Disabled, and busy, which keeps its name and its place.", on: .page) {
            VStack(spacing: Space.s3) {
                row {
                    button("Back", .secondary).disabled(true)
                    button("Next", .primary, full: true).disabled(true)
                }
                button("Log Run", .label, full: true).trackerLabel(.brick).disabled(true)
                Button("Create Run") {}.buttonStyle(.concept(.primary, full: true, busy: true, busyLabel: "Saving"))
                row {
                    Button("Leave") {}.buttonStyle(.concept(.secondary, busy: true, busyLabel: "Leaving"))
                    Button("Done") {}.buttonStyle(.concept(.label, full: true, busy: true, busyLabel: "Saving"))
                        .trackerLabel(.moss)
                }
                GallerySaving()
            }
        }
    }

    private var onTheCanvas: some View {
        GalleryGroup("On the desktop canvas", note: "The secondary is outlined; Enter is the hint.", on: .canvas) {
            VStack(alignment: .leading, spacing: Space.s3) {
                row {
                    button("Back", .outline)
                    Button("Next: goal") {}.buttonStyle(.concept(.primary, full: true, kbd: "Enter"))
                }
                row {
                    button("Back", .outline, .md)
                    Button("Log Run") {}.buttonStyle(.concept(.label, size: .md, full: true, kbd: "L"))
                        .trackerLabel(.brick)
                }
                row {
                    Button("Cancel") {}.buttonStyle(.concept(.text, size: .sm, icon: .close, kbd: "Esc"))
                    KbdHint("N")
                    KbdHint("/")
                    KbdHint("Space")
                }
            }
            .environment(\.keyboardHintsVisible, true)
        }
    }

    private var onTheCheckin: some View {
        GalleryGroup("On the check-in", note: "White Start on the dark hero; text buttons take its colour.", on: .checkin) {
            VStack(alignment: .leading, spacing: Space.s3) {
                Button("Start") {}.buttonStyle(.concept(.onDark, full: true, iconEnd: .arrowRight))
                row {
                    button("Start", .onDark, .sm)
                    button("Start", .onDark, .sm).disabled(true)
                    Button("Later") {}.buttonStyle(.concept(.text, size: .sm, kbd: "L"))
                }
                row {
                    IconButton(label: "Leave the check-in", icon: .close, variant: .bare) {}
                    KbdHint("Esc")
                    KbdHint("N")
                }
            }
            .environment(\.keyboardHintsVisible, true)
        }
    }

    private var onACheckinCard: some View {
        GalleryGroup("On a check-in card", note: "Picks on the solid, the chosen one white.", on: .solid(.brick)) {
            VStack(alignment: .leading, spacing: Space.s3) {
                GalleryRunPicks(onCard: true)
                button("Log 5.9 km", .onSolid, full: true)
                row {
                    IconButton(label: "0.1 km less", icon: .minus, variant: .wash) {}
                    Button("Add a note") {}.buttonStyle(.concept(.text, icon: .pencil))
                    button("No run today", .text)
                }
            }
        }
    }

    private var onAMustardCard: some View {
        GalleryGroup("On a mustard card", note: "Ink on mustard; its picks are a light glass.", on: .solid(.mustard)) {
            VStack(spacing: Space.s3) {
                PickGroup(
                    label: "Quick picks",
                    options: [
                        PickOption(value: "same", title: "Same as Thursday"),
                        PickOption(value: "new", title: "Something new"),
                    ],
                    selection: "same", onChange: { _ in }, onCard: true)
                button("Log the same again", .onSolid, full: true)
                button("Change it first", .onSolidOutline, .sm, full: true)
            }
        }
    }

    private var quickPicks: some View {
        GalleryGroup("Quick picks", note: "The tint and its ink; the chosen one is ringed.", on: .page) {
            VStack(alignment: .leading, spacing: Space.s3) {
                GalleryRunPicks(onCard: false).trackerLabel(.brick)
                GalleryGlasses().trackerLabel(.slate)
                row {
                    Pick("Okay") {}.trackerLabel(.plum)
                    Pick("Done", selected: true) {}.trackerLabel(.moss)
                    Pick("80 kg") {}.trackerLabel(.kraft).disabled(true)
                }
            }
        }
    }

    private var iconButtons: some View {
        GalleryGroup("Icon buttons", note: "Never under 44 points, and always named.", on: .page) {
            VStack(alignment: .leading, spacing: Space.s3) {
                row {
                    IconButton(label: "Find people", icon: .search) {}
                    IconButton(label: "Invite someone from Bluesky", icon: .invite) {}
                    IconButton(label: "Notifications, 2 new", icon: .bell, badge: true) {}
                    IconButton(label: "Close", icon: .close) {}
                    GalleryStar()
                }
                row {
                    IconButton(label: "More: block or report", icon: .dots, variant: .bare) {}
                    IconButton(label: "Share profile", icon: .share, variant: .bare) {}
                    IconButton(label: "Notifications", icon: .bell, variant: .bare, badge: true) {}
                    IconButton(label: "Search", icon: .search) {}.disabled(true)
                    IconButton(label: "Edit", icon: .pencil, variant: .outline) {}
                }
                row {
                    IconButton(label: "0.1 km less", icon: .minus, size: .sm) {}
                    IconButton(label: "1 km less", icon: .minus, size: .md) {}
                    IconButton(label: "0.1 km more", icon: .plus, size: .lg) {}
                    GalleryNote("44, 48, 52")
                }
            }
        }
    }

    private func row(@ViewBuilder _ content: () -> some View) -> some View {
        ButtonRow { content() }
    }

    private func button(
        _ title: String, _ variant: ButtonVariant, _ size: ButtonSize = .lg, full: Bool = false
    ) -> some View {
        Button {} label: { ButtonLabel(title) }.buttonStyle(.concept(variant, size: size, full: full))
    }
}

private struct GalleryRunPicks: View {
    let onCard: Bool
    @State private var value = 5.9

    var body: some View {
        PickGroup(
            label: "Quick picks",
            options: [
                PickOption(value: 5, title: "5 km"),
                PickOption(value: 5.9, title: "5.9 km", sub: "reaches 20"),
                PickOption(value: 10, title: "10 km"),
            ],
            selection: value, onChange: { value = $0 }, onCard: onCard)
    }
}

private struct GalleryGlasses: View {
    @State private var value = 8

    var body: some View {
        PickGroup(
            label: "Glasses",
            options: (6...9).map { PickOption(value: $0, title: "\($0)", sub: $0 == 8 ? "reaches 8" : nil) },
            selection: value, onChange: { value = $0 })
    }
}

private struct GalleryStar: View {
    @State private var on = true

    var body: some View {
        IconButton(label: "Star", icon: .star, pressed: on) { on.toggle() }
    }
}

/// Busy for eight seconds at a press, and deaf to another meanwhile: long enough
/// for a UI test's second press on a busy Mac.
private struct GallerySaving: View {
    @State private var saves = 0
    @State private var isSaving = false

    var body: some View {
        ButtonRow {
            Button("Save") {
                saves += 1
                isSaving = true
                Task {
                    try? await Task.sleep(for: .seconds(8))
                    isSaving = false
                }
            }
            .buttonStyle(.concept(.secondary, size: .md, busy: isSaving, busyLabel: "Saving"))
            GalleryNote("Saves so far: \(saves)")
        }
    }
}

/// A one-tap action, pressed to see its mark play.
private struct GalleryJustDone: View {
    @State private var done = false

    var body: some View {
        GalleryGroup("Just done", note: "It pops once as it turns done, and its check draws in from the left. Turning it back does nothing.", on: .surface) {
            HStack(spacing: Space.s4) {
                Button {
                    done.toggle()
                } label: {
                    let l = TrackerLabel.moss.palette
                    ConceptIconView(.check, size: 24, scales: false)
                        .doneTick()
                        .foregroundStyle(done ? l.onSolid : l.ink)
                        .frame(width: 52, height: 46)
                        .background(done ? l.solid : l.tint, in: .rounded(Radius.trackerRowAction))
                }
                .buttonStyle(.plain)
                .justDone(done)
                .accessibilityLabel(Text(verbatim: "Stretch, done"))
                .accessibilityAddTraits(.isToggle)
                .accessibilityAddTraits(done ? .isSelected : [])
                Text(verbatim: "Stretch").type(.row)
            }
        }
    }
}

/// `ActionTarget`: the same button as an action and as a link.
private struct GalleryLinks: View {
    @State private var presses = 0

    var body: some View {
        GalleryGroup("Where a press leads", note: "An action, or a page further in.", on: .surface) {
            VStack(alignment: .leading, spacing: Space.s2) {
                ActionLink(target: .perform { presses += 1 }) { Text(verbatim: "Press") }
                    .buttonStyle(.concept(.secondary, size: .sm))
                GalleryNote("Presses so far: \(presses)")
                ActionLink(target: .navigate(GalleryLinkedPage(words: "A page further in"))) { Text(verbatim: "Open") }
                    .buttonStyle(.concept(.secondary, size: .sm))
            }
        }
        .navigationDestination(for: GalleryLinkedPage.self) { page in
            Text(verbatim: page.words).type(.title)
        }
    }
}

private struct GalleryLinkedPage: Hashable {
    let words: String
}
#endif
