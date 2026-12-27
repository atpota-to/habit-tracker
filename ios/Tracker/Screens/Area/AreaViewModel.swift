// An area's page over the store (docs/ios/port/12-screens-trackers.md §3.3 to
// §3.6; `src/hooks/useArea.js`, `src/screens/area/Area.jsx`): the folder, the
// private part the store holds for it and the rows of the challenges in it,
// joined, and the edits, each written at once. What it says and what an edit
// writes are TrackerKit's `AreaEdit`; the store splits every order it is given
// between the public folder and the part, so nothing here names a private
// tracker in public.
//
// Every edit reads the area as it is at that moment, so two quick ones never
// undo each other.

import SwiftUI
import TrackerKit

/// What an area's address shows (§3.3).
enum AreaRouteState: Hashable {
    /// Its shape, while a handle in the link or the first load is out.
    case loading
    /// The link's handle didn't lead to an account.
    case unresolved(MissingRecord)
    /// Someone else's, which has no page: their profile.
    case remote(did: String)
    /// One of yours that isn't here.
    case missing(MissingRecord)
    case page(uri: String)

    @MainActor init(_ record: RecordUriState, store: TrackerStore, online: Bool) {
        guard let uri = record.uri else {
            self = switch record.status {
            case .resolving, .ready: .loading
            case .missing: .unresolved(.unresolved(.missing, .area))
            case .offline: .unresolved(.unresolved(.offline, .area))
            case .failed: .unresolved(.unresolved(.failed, .area))
            }
            return
        }
        guard MissingRecord.isMine(uri, did: store.did) else {
            self = .remote(did: Permalinks.splitAtUri(uri)?.did ?? "")
            return
        }
        if store.area(uri) != nil {
            self = .page(uri: uri)
        } else {
            let why = TrackerPage.missingState(store.loadFacts, online: online)
            self = MissingRecord.yours(why, .area).map(AreaRouteState.missing) ?? .loading
        }
    }

    /// The first load failed and this page says so, so the toast needn't.
    @MainActor static func saysLoadError(_ uri: String?, store: TrackerStore) -> Bool {
        guard let uri, store.status == .error else { return false }
        return store.area(uri) == nil && MissingRecord.isMine(uri, did: store.did)
    }
}

extension TrackerStore {
    /// The folder `uri` names, when it is one of your areas.
    func area(_ uri: String) -> FolderRef? { folders.first { $0.uri == uri && Areas.isAreaFolder($0, did: did) } }
}

/// One member as its row reads it.
struct AreaRow: Identifiable, Hashable {
    enum Content: Hashable {
        case tracker(TrackerRef)
        case challenge(ChallengeListItem, ChallengeRef)
        /// A challenge you joined, while it is read.
        case loading
        case unread(ChallengeListItem)
    }

    var id: String
    var content: Content
    var name: String
    /// Its place among the rows, and how many there are.
    var index: Int
    var count: Int

    var isFirst: Bool { index == 0 }
    var isLast: Bool { index == count - 1 }
    /// "2 of 5", which a numbered list on the web says of each row.
    var place: String { "\(index + 1) of \(count)" }
}

struct AreaContent {
    var folder: FolderRef
    var area: AreaEdit
    var rows: [AreaRow]
    /// Over what this device kept when a refresh failed.
    var notice: LoadNotice?
    /// The private trackers that can't be drawn here.
    var setAside: String?
}

@MainActor @Observable final class AreaViewModel {
    let uri: String
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let challenges: ChallengeListModel
    /// The page as it was when its area was deleted, drawn while it leaves.
    private var leaving: AreaContent?

    init(_ cx: SocialContext, uri: String) {
        self.cx = cx
        self.uri = uri
        challenges = ChallengeListModel(cx)
    }

    /// Reads the challenges in it that aren't yours.
    func start() { challenges.start() }
    func stop() { challenges.stop() }

    private var store: TrackerStore { cx.store }

    // MARK: - The page

    /// nil once the area is gone.
    var content: AreaContent? { leaving ?? read() }

    private func read() -> AreaContent? {
        guard let now = current() else { return nil }
        let items = Dictionary(now.items.map { ($0.uri, $0) }, uniquingKeysWith: { $1 }), drawn = now.area.drawn
        let rows = drawn.enumerated().map { i, member in
            AreaRow(id: member.uri, content: Self.content(member, items[member.uri]), name: now.area.rowName(member), index: i, count: drawn.count)
        }
        let parts = store.areaPartsState
        return AreaContent(
            folder: now.folder, area: now.area, rows: rows,
            // A first load that failed is the app's toast.
            notice: store.status == .ready ? LoadNotice.make(store.loadFacts, total: 1, online: cx.sync.online, stale: AreaEdit.stale) : nil,
            setAside: now.area.unavailableLine(partsLoading: parts.reachable && !parts.privateRead))
    }

    private static func content(_ member: AreaMember, _ item: ChallengeListItem?) -> AreaRow.Content {
        if member.kind != .challenge, let tracker = member.record { return .tracker(tracker) }
        guard let item else { return .loading }
        if let challenge = item.challenge { return .challenge(item, challenge) }
        return item.state == .loading ? .loading : .unread(item)
    }

    /// The area as it is now: the store's folder, its part and the join over
    /// them, with the challenges you made or joined.
    private func current() -> (folder: FolderRef, area: AreaEdit, items: [ChallengeListItem])? {
        guard let folder = store.area(uri) else { return nil }
        let items = challenges.items
        let area = AreaEdit(
            folder, part: store.folderPart(of: folder),
            model: store.areaMembers(of: folder, challenges: items.compactMap(\.challenge)),
            challenges: items.map { AreaChallenge(uri: $0.uri, record: $0.challenge, isGone: $0.state == .missing) },
            loaded: store.loadedAt != nil)
        return (folder, area, items)
    }

    // MARK: - Its members

    /// What Add offers, by Trackers' search. One in your personal space only
    /// while the area's part can be written.
    func candidates(_ query: String = "") -> [AreaMember] {
        guard let now = current() else { return [] }
        return Areas.areaCandidates(
            order: now.area.order, trackers: store.trackers, challenges: now.items.compactMap(\.challenge),
            partSpace: store.areaGate(for: now.folder) == .ready ? store.areaPartsState.partSpace : nil, query: query)
    }

    /// - Returns: what to say; nil for a write the store refused, having said
    ///   why.
    func add(_ uris: [String]) -> String? {
        guard let now = current(), let order = now.area.add(uris) else { return nil }
        // Read before the store changes, which offers them no more.
        let said = now.area.added(uris, offered: candidates())
        return store.setAreaMembers(now.folder, order).ok ? said : nil
    }

    /// Takes one out, with Undo.
    ///
    /// - Returns: where focus goes; nil when nothing was written.
    func remove(_ member: String) -> AreaEdit.Focus? {
        guard let now = current(), let index = now.area.drawn.firstIndex(where: { $0.uri == member }),
              let removal = now.area.remove(member), store.setAreaMembers(now.folder, removal.order).ok else { return nil }
        cx.toasts.push(removal.toast, ttl: Self.undoTTL, action: ToastAction(label: "Undo") { [self] in
            guard let now = current(), let order = removal.undone(now.area.order) else { return }
            store.setAreaMembers(now.folder, order)
        })
        return AreaEdit.focus(removed: index, left: now.area.drawn.count - 1)
    }

    /// One place up or down.
    ///
    /// - Returns: what to say.
    func move(_ member: String, up: Bool) -> String? { write { $0.move(member, up: up) } }

    /// Dragged to stand before `next`, or last.
    func drop(_ member: String, before next: String?) -> String? { write { $0.drop(member, before: next) } }

    private func write(_ move: (AreaEdit) -> AreaEdit.Move?) -> String? {
        guard let now = current(), let move = move(now.area) else { return nil }
        return store.setAreaMembers(now.folder, move.order).ok ? move.said : nil
    }

    private static let undoTTL: Duration = .seconds(6)

    // MARK: - The area

    /// - Returns: whether it was written; the store has said why not.
    func save(name: String, description: String) -> Bool {
        guard let now = current() else { return false }
        return store.updateFolder(now.folder, ["name": .set(.string(name)), "description": .set(.string(description))])?.ok != false
    }

    /// Deletes the area and its part, with Undo. `leave` goes first, and what
    /// was on the page stays drawn as it does, so it never says the area is
    /// gone.
    func delete(leave: () -> Void) {
        guard let now = current(), let content = read() else { return }
        leaving = content
        leave()
        let deletion = store.deleteFolder(now.folder)
        cx.toasts.push(now.area.deleted, ttl: Self.undoTTL, action: ToastAction(label: "Undo") { [store] in
            if let deletion { store.restoreArea(deletion) }
        })
    }
}
