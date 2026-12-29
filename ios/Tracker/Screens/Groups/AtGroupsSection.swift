// Groups and challenges' "Groups" (docs/ios/port/13-screens-social-you.md
// §6.10; `src/screens/groups/AtGroupsSection.jsx`): your Atmosphere Groups, the
// invites waiting, Join a group, and under them groups to find. `AtGroupsList`
// has the words and `AtGroupsListModel` the rows. A message or a name in one is
// a stranger's, so it is drawn as it stands.

import SwiftUI
import TrackerKit

struct AtGroupsSection: View {
    @Bindable var model: AtGroupsListModel
    @Environment(\.layoutMode) private var layout
    @Environment(AppRouter.self) private var router

    var body: some View {
        if model.isShown {
            GroupsSection(title: AtGroupsList.title, action: SectionAction(label: AtGroupsList.newGroup, target: .perform { router.openNewGroup(kind: .own) })) {
                if model.body == .loading {
                    LoadingRegion(label: AtGroupsList.loading) { SkeletonText(lines: 2) }
                        .padding(.horizontal, 6).padding(.top, Space.s2).clearOfFoot(layout)
                } else {
                    groups
                }
            }
            .sheet(isPresented: $model.isJoining) { OpenGroupSheet(model: model) }
            // Only once some came back: it is a way in, and never says that
            // there are none.
            let found = model.found
            if !found.isEmpty {
                GroupsSection(title: AtGroupsList.findTitle) {
                    ConceptList(label: AtGroupsList.findLabel) { ForEach(found) { AtGroupsRow(row: $0) } }
                }
            }
        }
    }

    @ViewBuilder private var groups: some View {
        let invites = model.invites
        if !invites.isEmpty { ConceptList(label: AtGroupsList.invitesLabel) { ForEach(invites) { AtGroupsRow(row: $0) } } }
        switch model.body {
        case .rows(let rows): ConceptList(label: AtGroupsList.groupsLabel) { ForEach(rows) { AtGroupsRow(row: $0) } }
        case .failed: GroupReadFailed(AtGroupsList.failed) { Task { await model.refresh() } }
        case .none: GroupsLine(AtGroupsList.none)
        case .loading: EmptyView()
        }
        if model.needsGrant { GroupsLine(AtGroupsList.needsGrant) }
        Button(AtGroupsList.join.title) { model.isJoining = true }
            .buttonStyle(.concept(.secondary, size: .sm))
            .padding(.top, Space.s3)
            .padding(.bottom, Space.s2)
    }
}

/// A group, with your standing in it, the message that came with an invite, or
/// what one to find is about.
private struct AtGroupsRow: View {
    let row: AtGroupsListModel.Row
    @Environment(AppRouter.self) private var router

    var body: some View {
        let name = row.name.isEmpty ? AtGroupsList.nameless : row.name
        ListRow(title: name, subtitle: row.line.isEmpty ? nil : row.line, target: .perform { router.openGroup(row.ref) }) {
            GroupFace(did: row.did, name: name, cid: row.avatarCid)
        }
        .opens(.group(uri: row.ref))
    }
}
