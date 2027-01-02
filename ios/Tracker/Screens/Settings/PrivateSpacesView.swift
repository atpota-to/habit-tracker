// Private spaces (docs/ios/port/13-screens-social-you.md §16;
// `src/screens/settings/Spaces.jsx`): whether they work on this account, and
// what is in them: your own space, and your groups. `SpaceSettingsModel` has
// the gate and the counts.

import SwiftUI
import TrackerKit

struct PrivateSpacesView: View {
    @Environment(\.social) private var social

    var body: some View {
        ScreenScaffold("Private spaces", isRoot: false) {
            if let social { PrivateSpaces(model: SpaceSettingsModel(social)) }
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}

/// How many rows a list shows before "3 more".
private let shownRows = 5

private struct PrivateSpaces: View {
    @State private var model: SpaceSettingsModel

    init(model: SpaceSettingsModel) { _model = State(initialValue: model) }

    var body: some View {
        let gate = model.gate
        Group {
            switch gate.state {
            case .checking:
                LoadingRegion(label: "Checking whether private spaces work on this account") {
                    SkeletonRow()
                    SkeletonRow()
                }
            case .ready:
                VStack(alignment: .leading, spacing: Space.s6) {
                    JustYou(model: model)
                    YourGroups(rows: model.groups)
                    SectionBlock(title: "On this account") {
                        VStack(alignment: .leading, spacing: 0) {
                            SectionLine("Private spaces work here. \(SpaceCopy.beta)")
                            CheckAgain(model: model)
                        }
                    }
                    .settingsPanel(foot: Space.s4)
                    PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) {
                        Text("Only a space’s members can ask for what’s in it.")
                    }
                    .padding(.horizontal, 6)
                }
            case .off:
                EmptyState(title: gate.title ?? "", message: [gate.line, gate.after].compactMap { $0 }.joined(separator: " "), icon: .lock) {
                    // Nothing a check can change until you sign out and back in:
                    // the grant comes with the session.
                    if gate.reason != "backend" { CheckAgain(model: model, saysOffline: gate.reason == nil, isCentred: true) }
                }
            }
        }
        // What a check found, read out whichever of these the page turned to.
        .onChange(of: model.said.text) { _, words in
            if !words.isEmpty { AccessibilityNotification.Announcement(words).post() }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

/// Check again; offline it is off and says why, unless the words above it
/// already do.
private struct CheckAgain: View {
    let model: SpaceSettingsModel
    var saysOffline = false
    var isCentred = false

    var body: some View {
        let said = model.said.quiet ? "" : model.said.text
        VStack(alignment: isCentred ? .center : .leading, spacing: 0) {
            SectionActions {
                Button("Check again") { Task { await model.recheck() } }
                    .buttonStyle(.concept(.secondary, size: .sm, busy: model.isChecking, busyLabel: "Checking"))
                    .disabled(!model.isOnline)
            }
            if !model.isOnline, !saysOffline { SectionLine("You’re offline. Checking needs a connection.") }
            if !said.isEmpty {
                // Read out by the page, which stays while this comes and goes.
                Text(verbatim: said).type(.caption, weight: .bold).foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(EdgeInsets(top: Space.s2, leading: 6, bottom: 0, trailing: 6))
            }
        }
        .multilineTextAlignment(isCentred ? .center : .leading)
    }
}

private struct JustYou: View {
    let model: SpaceSettingsModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        let personal = model.personal
        SectionBlock(title: "Just you", meta: personal.words) {
            VStack(alignment: .leading, spacing: 0) {
                if !personal.exists {
                    SectionLine("It’s made the first time you keep a tracker in it, or now.")
                    SectionActions {
                        Button("Make it now") { Task { await model.makePersonal() } }
                            .buttonStyle(.concept(.secondary, size: .sm, busy: model.isMaking, busyLabel: "Making it"))
                            .disabled(!model.isOnline)
                    }
                    if !model.isOnline { SectionLine("You’re offline. Making it needs a connection.") }
                } else {
                    if personal.trackers.isEmpty {
                        SectionActions {
                            Button("New tracker") { router.openCreate(startIn: .personal) }
                                .buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
                        }
                    } else {
                        TrackerRows(label: "Trackers only you can open", rows: personal.trackers) { tracker in
                            let value = tracker.tracker
                            return (tracker.uri, value.name.isEmpty ? "Untitled" : value.name, value.archivedAt == nil ? nil : "Archived", tracker)
                        }
                    }
                    if !personal.forms.isEmpty {
                        TrackerRows(
                            label: personal.forms.contains(where: \.routes) ? "Columns and routes only you can open" : "Columns only you can open",
                            rows: personal.forms
                        ) { form in (form.uri, form.name, form.subtitle, form.tracker) }
                    }
                }
            }
        }
        .settingsPanel(foot: Space.s4)
    }
}

/// The first of a list of trackers, each opening its page, and how many more
/// there are.
private struct TrackerRows<Row>: View {
    let label: String
    let rows: [Row]
    let read: (Row) -> (uri: String, name: String, subtitle: String?, tracker: TrackerRef)
    @Environment(AppRouter.self) private var router

    var body: some View {
        let more = rows.count - shownRows
        ConceptList(label: label) {
            ForEach(rows.prefix(shownRows).map(read), id: \.uri) { row in
                ListRow(title: row.name, subtitle: row.subtitle, target: .perform { router.openTracker(row.uri) }) {
                    RowIcon(emoji: TrackerGlyph.emoji(for: row.tracker), color: TrackerLabels.colorIdOf(row.tracker))
                }
                .opens(.tracker(uri: row.uri, suffix: nil))
            }
            if more > 0 {
                ListRow(title: "\(more) more", subtitle: "In Trackers", target: .perform { router.openTrackers() })
            }
        }
    }
}

private struct YourGroups: View {
    let rows: [GroupRow]
    @Environment(AppRouter.self) private var router

    var body: some View {
        SectionBlock(title: "Circles", meta: rows.isEmpty ? nil : JSFormat.pluralize(rows.count, "circle")) {
            VStack(alignment: .leading, spacing: 0) {
                if rows.isEmpty {
                    SectionLine("No circles yet.")
                } else {
                    ConceptList(label: "Your circles") {
                        ForEach(rows) { group in
                            ListRow(
                                title: group.name.isEmpty ? GroupKind.namelessCircle : group.name,
                                subtitle: SpacesView.groupRowWords(mine: group.mine, members: group.members),
                                target: .perform { router.openGroup(group.uri) }
                            ) {
                                RowIcon(icon: .lock, tone: .neutral)
                            }
                            .opens(.group(uri: group.uri))
                        }
                    }
                }
                SectionActions {
                    Button("New circle") { router.openNewGroup() }.buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
                }
            }
        }
        .settingsPanel(foot: Space.s4)
    }
}
