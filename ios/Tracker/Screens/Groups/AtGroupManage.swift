// Run the group (docs/ios/port/13-screens-social-you.md §6.10;
// `AtGroupPage.jsx#ManageBlock`): what this account's roles let it change, one
// row for each. All of it is done signed in as the group, so until then there
// is only the way in.

import SwiftUI
import TrackerKit

struct RunAtGroup: View {
    let model: AtGroupPageModel
    let run: AtGroupPageModel.Run
    /// How often VoiceOver was handed to the first of the rows.
    @State private var turn = 0
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        GroupsSection(title: AtGroupPage.runTitle, carded: false) {
            switch run {
            case .loading:
                LoadingRegion(label: AtGroupPage.sessionLoading) { SkeletonText(lines: 1) }.padding(.horizontal, 6).padding(.top, Space.s2)
            case .failed: GroupReadFailed(AtGroupPage.sessionFailed) { model.retry() }
            case .signIn: signIn
            case .rows(let rows): signedIn(rows)
            }
        }
    }

    private var waits: String { sync.online ? "" : AtGroupPage.needsConnection }
    private var hint: Text { Text(verbatim: waits) }

    private var signIn: some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            AtGroupSmall(AtGroupPage.signInLine(model.name))
            Button(AtGroupPage.signIn.label, action: goIn)
                .buttonStyle(.concept(.primary, size: .sm, busy: model.doing == .signIn, busyLabel: AtGroupPage.signIn.busy, waits: !sync.online))
                .accessibilityHint(hint)
                .padding(.horizontal, 6)
        }
        .padding(.top, Space.s1)
    }

    /// The button gives way to what it was pressed for, and VoiceOver goes there.
    private func goIn() {
        Task {
            await model.signIn()
            guard case .rows = model.run else { return }
            try? await Task.sleep(for: .milliseconds(50))
            turn += 1
        }
    }

    private func signedIn(_ rows: [AtGroupPage.RunRow]) -> some View {
        VStack(alignment: .leading, spacing: Space.s3) {
            ConceptList(label: AtGroupPage.runTitle) {
                ForEach(rows) { row in
                    ListRow(title: row.title, subtitle: row.subtitle.isEmpty ? nil : row.subtitle, value: value(of: row),
                            // Set up tracking leads nowhere: the press does it.
                            chevron: row.id != .setUp, target: .perform { Task { await model.open(row.id) } })
                        .hinted(waits)
                        .takesVoiceOver(row.id == rows.first?.id ? turn : 0)
                }
            }
            AtGroupSmall(AtGroupPage.signedIn)
            FlowLayout(spacing: Space.s3, lineSpacing: Space.s2) {
                Button(AtGroupPage.signOut.label) { Task { await model.signOut() } }
                    .buttonStyle(.concept(.secondary, size: .sm, busy: model.doing == .signOut, waits: !sync.online))
                    .accessibilityHint(hint)
                if model.canDelete {
                    Button(AtGroupPage.deleteLabel) { model.openDelete() }
                        .buttonStyle(.concept(.secondary, size: .sm, waits: !sync.online))
                        .accessibilityHint(hint)
                }
            }
        }
    }

    private func value(of row: AtGroupPage.RunRow) -> ListRowValue? {
        if row.id == .setUp, model.doing == .setUp { return ListRowValue(AtGroupPage.setUp.busy) }
        return row.value.isEmpty ? nil : ListRowValue(row.value)
    }
}
