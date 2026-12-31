// An Atmosphere Group's picture, or its initials (docs/ios/port/
// 13-screens-social-you.md §6.10; C-293; `useAtGroups.js#useGroupAvatar`). The
// picture is read as you, through the backend, and is in no public place: so it
// is kept in memory only (`AtGroupPictures`), never in the cache on disk that
// `RemoteImage` reads through.

import SwiftUI
import TrackerKit

struct GroupFace: View {
    /// nil while the group is only a name.
    let did: String?
    let name: String
    /// Its picture (`AtGroupProfile.avatarCid`); nil for none.
    let cid: String?
    var size = AvatarSize.s40

    @State private var shown: Shown?
    @Environment(\.social) private var social
    @Environment(\.displayScale) private var scale

    /// Which picture it is of, and as whom it was read.
    private struct Picture: Hashable { var account, group, cid: String }
    private struct Shown { var of: Picture, image: CGImage }

    var body: some View {
        // Its initials stay while it is read, and where it can't be. Its name is
        // beside it, so it says nothing of its own.
        Avatar(name: name.hasPrefix("@") ? String(name.dropFirst()) : name, size: size, picture: shown?.of == wanted ? shown?.image : nil)
            .task(id: wanted) { await read() }
    }

    private var wanted: Picture? {
        guard let account = social?.store.did, let did, let cid, !cid.isEmpty else { return nil }
        return Picture(account: account, group: did, cid: cid)
    }

    private func read() async {
        guard let wanted, shown?.of != wanted, let pictures = social?.services.groupPictures,
              let found = await pictures.picture(of: wanted.group, cid: wanted.cid, as: wanted.account),
              let image = await Self.decoded(found.data, side: size.diameter * scale), !Task.isCancelled else { return }
        shown = Shown(of: wanted, image: image)
    }

    @concurrent private nonisolated static func decoded(_ data: Data, side: CGFloat) async -> CGImage? {
        RemotePicture.picture(data, filling: side)
    }
}
