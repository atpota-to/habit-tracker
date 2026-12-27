// The gallery's "Overlays" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/14-Overlays.jsx`: examples of the primitives in
// `DesignSystem/Overlays/`. A sheet is the system's to present, so the ones here
// are opened, not pictured. DEBUG only.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryOverlays: View {
    var body: some View {
        GallerySheets()
        GalleryMenu()
        GalleryToasts()
    }
}

private struct GallerySheets: View {
    private enum Sheet: String, Identifiable {
        case log, join, leave

        var id: Self { self }
    }

    /// `-gallery-sheet leave` opens on one.
    @State private var open = UserDefaults.standard.string(forKey: "gallery-sheet").flatMap(Sheet.init)

    var body: some View {
        GalleryGroup("Sheets", note: "A log sheet with a tracker’s icon and a close button; a join sheet with Cancel in its foot; a question with nothing between its head and its foot.", on: .page) {
            ButtonRow(spacing: Space.s3) {
                Button { open = .log } label: { ButtonLabel("Log a run") }
                    .buttonStyle(.concept(.label, icon: .plus)).trackerLabel(.brick)
                Button { open = .leave } label: { ButtonLabel("Leave the challenge") }
                    .buttonStyle(.concept(.secondary))
                Button { open = .join } label: { ButtonLabel("Join") }.buttonStyle(.concept(.primary))
            }
        }
        .sheet(item: $open) { sheet in
            switch sheet {
            case .log: GalleryLogSheet { open = nil }
            case .join: join
            case .leave: leave
            }
        }
    }

    private var join: some View {
        SheetScaffold(
            title: "Join 100 km in November", description: "Reach 100 km between 1 and 30 November.", showClose: false
        ) {
            VStack(alignment: .leading, spacing: Space.s5) {
                GalleryCountItWith()
                PrivacyNote(kind: .public, size: .md, tone: .ink) {
                    Text(verbatim: "Joining is public: your name and November km show on the board. Leave any time; your runs stay yours.")
                }
            }
        } footer: {
            cancel
            Button { open = nil } label: { ButtonLabel("Join") }.buttonStyle(.concept(.primary, full: true))
        }
    }

    private var leave: some View {
        ConfirmSheet(
            title: "Leave Autumn kilometres?", message: "Your name comes off the board. Your runs stay yours.",
            keep: ConfirmAnswer(DesignStrings.cancel) { open = nil },
            confirm: ConfirmAnswer("Leave") {
                try? await Task.sleep(for: .seconds(1))
                open = nil
            }, busyLabel: "Leaving")
    }

    private var cancel: some View {
        Button { open = nil } label: { ButtonLabel(DesignStrings.cancel) }
            .buttonStyle(.concept(.secondary))
            .keyboardShortcut(.cancelAction)
    }
}

private struct GalleryLogSheet: View {
    let close: () -> Void
    @State private var day = DayChoice.today
    @State private var date = Date.now
    @State private var km = 5.9
    @State private var note = ""
    @Environment(\.locale) private var locale

    var body: some View {
        SheetScaffold(
            title: "Log a run", description: "This week: 14.1 of 20 km", leading: RowIcon(icon: .run, color: .brick),
            escapeCloses: false
        ) {
            VStack(alignment: .leading, spacing: Space.s5) {
                DayPicker(day: $day, date: $date, range: ...Date.now)
                AmountInput(
                    value: $km, step: 0.1, unit: "km", label: "Distance in km", picks: GalleryInputs.runPicks,
                    showLog: false, surface: .page)
                VStack(alignment: .leading, spacing: Space.s2) {
                    ConceptField(label: "Note", text: $note, prompt: "How did it go?")
                    PrivacyNote(kind: .public) {
                        Text(verbatim: "Run is public, so this entry and its note will be too.")
                    }
                }
            }
        } footer: {
            Button(action: close) { ButtonLabel(DesignStrings.cancel) }
                .buttonStyle(.concept(.secondary))
                .keyboardShortcut(.cancelAction)
            Button(action: close) { ButtonLabel("Log \(StepValue.text(km, step: 0.1, locale: locale)) km") }
                .buttonStyle(.concept(.label, full: true))
        }
        .trackerLabel(.brick)
    }
}

private struct GalleryMenu: View {
    @State private var said = "Nothing chosen yet."

    var body: some View {
        GalleryGroup("Menu", note: "The same items on a long press of the words beside it.", on: .page) {
            HStack(spacing: Space.s3) {
                MoreMenu(label: "More: block or report", items: items)
                Text(verbatim: said).type(.rowSm, weight: .semibold)
                    .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
                    .contentShape(.rect)
                    .contextMenu { MenuItems(items) }
                MoreMenu(label: "More: leave", variant: .fill, items: items)
            }
        }
    }

    private var items: [MenuItem] {
        [
            MenuItem(title: "Report", icon: .flag) { said = "Chose Report." },
            MenuItem(title: "Block", icon: .block) { said = "Chose Block." },
            MenuItem(title: "Mute", icon: .eyeOff, disabled: true) { said = "Chose Mute." },
            MenuItem(title: "Leave group", icon: .leave, separated: true) { said = "Chose Leave group." },
        ]
    }
}

private struct GalleryToasts: View {
    @State private var isShown = true
    @State private var isHeld = false

    var body: some View {
        GalleryGroup("Toasts", note: "Ink on the surface; an error has an icon, never red words.", on: .canvas) {
            VStack(alignment: .leading, spacing: Space.s2) {
                if isShown {
                    ToastView(
                        message: "Mood: Good", action: (DesignStrings.undo, { isShown = false }),
                        onDismiss: { isShown = false }, onHold: { isHeld = $0 })
                } else {
                    Button { isShown = true } label: { ButtonLabel("Show it again") }
                        .buttonStyle(.concept(.secondary, size: .sm))
                }
                ToastView(message: "Saved. It will sync when you’re back online.")
                ToastView(message: "Couldn’t post to Bluesky.", tone: .error, action: ("Try again", {}))
                ToastView(message: "You’re offline. Logging still works.", icon: .offline)
                GalleryNote(isHeld ? "The first one is held." : "The first one’s clock runs.")
            }
        }
    }
}
#endif
