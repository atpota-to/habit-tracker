// The sheets over an Atmosphere Group's page that change one thing or someone
// (docs/ios/port/13-screens-social-you.md §6.10; `AtGroupPage.jsx#EditSheet`,
// `#PolicySheet`, `#RolesSheet`, `#InviteSheet`, `GroupAdminSheets.jsx#InvitesSentSheet`).

import PhotosUI
import SwiftUI
import TrackerKit

// MARK: - Its details

/// Its name, picture, about and website.
struct GroupDetailsSheet: View {
    @State private var model: AtGroupDetailsModel
    /// `AtGroupProblem.field`.
    @FocusState private var focus: String?

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupDetailsModel(social, group: group))
    }

    var body: some View {
        GroupSettingSheet(model: model, canGo: model.canSave) { await model.save() } fix: { focus = $0 } content: {
            GroupPictureField(model: model)
            ConceptField(label: AtGroupAdmin.nameLabel, text: $model.draft.displayName, error: model.nameError, maxLength: AtGrp.nameMax)
                .focused($focus, equals: "name")
            ConceptTextArea(label: AtGroupAdmin.aboutLabel, text: $model.draft.description, minLines: 3, maxLength: AtGrp.descriptionMax)
            ConceptField(label: AtGroupAdmin.websiteLabel, text: $model.draft.website, error: model.websiteError, kind: .url)
                .focused($focus, equals: "website")
        }
    }
}

/// The group's picture as it will be, and the way to another.
private struct GroupPictureField: View {
    let model: AtGroupDetailsModel
    @State private var item: PhotosPickerItem?
    /// The pick, ready to draw.
    @State private var shown: UIImage?
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isLarge = textSize.isAccessibilitySize, name = model.draft.displayName, label = model.pictureLabel
        let side = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s3)) : AnyLayout(HStackLayout(spacing: Space.s3))
        side {
            GroupFace(did: model.desk.group, name: name.isEmpty ? "?" : name, cid: model.avatarCid, size: .s60)
                .overlay {
                    if let shown {
                        Image(uiImage: shown).resizable().scaledToFill()
                            .accessibilityIgnoresInvertColors()
                            .accessibilityHidden(true)
                            .frame(width: AvatarSize.s60.diameter, height: AvatarSize.s60.diameter)
                            .clipShape(.circle)
                    }
                }
            PhotosPicker(selection: $item, matching: .images) { Text(verbatim: label) }
                .buttonStyle(.concept(.secondary, size: .sm))
                .alsoCovers { button in
                    let side = AvatarSize.s60.diameter
                    return isLarge
                        ? CGRect(x: button.minX, y: button.minY - Space.s3 - side, width: side, height: side)
                        : CGRect(x: button.minX - Space.s3 - side, y: button.midY - side / 2, width: side, height: side)
                }
        }
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            // So that the same one can be picked again.
            item = nil
            Task { await read(picked) }
        }
    }

    private func read(_ item: PhotosPickerItem) async {
        do {
            try await model.pick { try await ImagePrep.prepare(item) }
            shown = model.picture.flatMap { UIImage(data: $0.data) }
        } catch {
            // The library's own words are about the library.
            toasts.push(((error as? ImagePrep.Failure) ?? .unreadable).localizedDescription, .error)
        }
    }
}

// MARK: - Who can join

struct JoinPolicySheet: View {
    @State private var model: AtGroupJoinPolicyModel

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupJoinPolicyModel(social, group: group))
    }

    var body: some View {
        GroupSettingSheet(model: model, canGo: model.canSave) { await model.save() } content: {
            ChoiceGroup(legend: model.words.title, hideLegend: true, selection: Binding { model.chosen } set: { if let choice = $0 { model.pick(choice) } }) {
                ForEach(AtGroupJoinPolicy.allCases, id: \.self) { ChoiceCard(value: $0, title: $0.label) }
            }
        }
    }
}

// MARK: - A member

/// Which roles a member has.
struct MemberRolesSheet: View {
    @State private var model: AtGroupMemberRolesModel

    init(_ social: SocialContext, group: String, did: String, name: String) {
        _model = State(initialValue: AtGroupMemberRolesModel(social, group: group, did: did, name: name))
    }

    var body: some View {
        GroupSettingSheet(model: model, canGo: model.canSave) { await model.save() } content: {
            RoleBoxes(hideLegend: true, model.boxes) { model.set($0, on: $1) }
            if let note = model.note { AtGroupSmall(note) }
        }
    }
}

// MARK: - Invites

/// Invite people. The page holds its model, so who is picked stays.
struct InvitePeopleSheet: View {
    @Bindable var model: AtGroupInvitesModel
    @FocusState private var isSearching: Bool
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        GroupSettingSheet(model: model, canGo: model.canSend) { await model.send() } content: {
            PeoplePicker(label: AtGroupAdmin.inviteLabel, model: model.picker, focus: $isSearching)
            ConceptTextArea(label: AtGroupPage.messageLabel, text: $model.message, minLines: 2, maxLength: AtGrp.messageMax)
        }
        .onAppear { if hasKeyboard { isSearching = true } }
    }
}

/// The invites it has out, each to take back.
struct InvitesOutSheet: View {
    @State private var model: AtGroupInvitesOutModel
    /// How often VoiceOver was handed to each row's Take back; "" is the line
    /// that none is left.
    @State private var turns: [String: Int] = [:]
    @Environment(\.dismiss) private var dismiss

    init(_ social: SocialContext, group: String) {
        _model = State(initialValue: AtGroupInvitesOutModel(social, group: group))
    }

    var body: some View {
        SheetScaffold(title: model.words.title) {
            switch model.body {
            case .reading: LoadingRegion(label: AtGroupAdmin.invitesOutLoading) { SkeletonText(lines: 2) }.padding(.horizontal, 6)
            case .failed(let busy): GroupReadFailed(AtGroupAdmin.invitesOutFailed, busy: busy) { model.retry() }
            case .refused: SheetLine(AtGroupAdmin.invitesOutRefused)
            case .none: SheetLine(AtGroupAdmin.noInvitesOut).takesVoiceOver(turns[""] ?? 0)
            case .rows(let rows):
                GroupSheetBody {
                    ConceptList(label: AtGroupAdmin.invitesOutTitle) {
                        ForEach(rows) { InviteOutRow(model: model, row: $0, turn: turns[$0.id] ?? 0, takeBack: takeBack) }
                    }
                }
            }
        } footer: {
            Button(model.words.go) { dismiss() }.buttonStyle(.concept(.secondary, full: true))
        }
        .runs(model)
    }

    private var rows: [AtGroupInvitesOutModel.Row] {
        if case .rows(let rows) = model.body { rows } else { [] }
    }

    /// The row goes with its answer: VoiceOver goes on to the next one's Take
    /// back, else to the line that none is left.
    private func takeBack(_ row: AtGroupInvitesOutModel.Row) {
        let at = rows.firstIndex { $0.id == row.id } ?? 0
        Task {
            await model.takeBack(row)
            let left = rows
            guard !left.contains(where: { $0.id == row.id }) else { return }
            // Once the rows have closed up.
            try? await Task.sleep(for: .milliseconds(50))
            turns[left.isEmpty ? "" : left[min(at, left.count - 1)].id, default: 0] += 1
        }
    }
}

private struct InviteOutRow: View {
    let model: AtGroupInvitesOutModel
    let row: AtGroupInvitesOutModel.Row
    let turn: Int
    let takeBack: (AtGroupInvitesOutModel.Row) -> Void
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        ListRow(title: row.name, subtitle: row.subtitle.isEmpty ? nil : row.subtitle) { PersonFace(person: row.person) } trailing: {
            Button(AtGroupAdmin.takeBack.label) { takeBack(row) }
                .buttonStyle(.concept(.secondary, size: .sm, busy: model.takingBack == row.id, busyLabel: AtGroupAdmin.takeBack.busy, waits: !sync.online))
                .accessibilityLabel(Text(verbatim: AtGroupAdmin.takeBackSpoken(row.name)))
                .accessibilityHint(Text(verbatim: sync.online ? "" : AtGroupPage.needsConnection))
                .takesVoiceOver(turn)
        }
    }
}
