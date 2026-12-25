// The replies under a check-in, and the field for one more (docs/ios/port/
// 13-screens-social-you.md §2.7; `src/screens/friends/FeedThread.jsx`): at the
// foot of its card on iPad, on its own page on both. A place is held for them
// while they are read, and a read that failed says so above the field, never as
// a thread nobody answered. Signed out it only reads.

import SwiftUI
import TrackerKit

/// An open thread and the names in it. The card over it holds one, so what the
/// card shows and what the thread shows are one reading.
@MainActor @Observable final class OpenThread {
    let model: ThreadModel
    @ObservationIgnored private let people: PeopleNamesModel
    @ObservationIgnored private let cx: SocialContext

    init(_ cx: SocialContext, item: FeedItem) {
        self.cx = cx
        let thread = ThreadModel(cx, uri: item.uri ?? "", item: item)
        model = thread
        people = PeopleNamesModel(cx) { [weak thread] in thread?.replies.map(\.did) ?? [] }
    }

    func start() {
        model.start()
        people.start()
    }

    func stop() {
        model.stop()
        people.stop()
    }

    func view(signedOut: Bool, privacy: String?) -> ThreadRows.View {
        let gate = model.gate, item = model.item
        return ThreadRows.view(
            comments: model.replies, me: (cx.store.did, ThreadRows.myName(cx.me())), profile: { [people] in people.person($0) },
            isRecord: item?.live != true && !model.uri.isEmpty && !SpaceURI.isSpace(model.uri), allowed: gate.allowed, reason: gate.reason,
            loaded: model.isLoaded, failed: model.hasFailed, online: cx.sync.online, live: cx.appView.live, signedOut: signedOut,
            privacy: privacy)
    }
}

struct FeedThreadView: View {
    let thread: OpenThread
    /// Whose check-in it is, for the field: "Reply to Mira".
    let replyTo: String?
    /// `FriendCard.privacy`.
    let privacy: String?
    /// Puts Block beside Report on other people's replies.
    let moderation: ModerationController?
    let focus: FocusState<Bool>.Binding
    let cx: SocialContext
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.services) private var services
    @Environment(AppRouter.self) private var router
    @Environment(\.pageScroller) private var scroller
    @Namespace private var field
    @State private var text = ""

    var body: some View {
        let view = thread.view(signedOut: isSignedOut, privacy: privacy)
        if !view.isEmpty {
            VStack(alignment: .leading, spacing: Space.s2) {
                switch view.reading {
                case .loading: placeholder
                case .failed:
                    ReadFailed(ThreadRows.failed, offline: ThreadRows.offline, busy: thread.model.isRetrying) { thread.model.retry() }
                        .frame(minHeight: Size.target)
                case nil: EmptyView()
                }
                if let note = view.fieldNote {
                    FeedRepliesView(replies: replies(view), text: $text, replyTo: replyTo, note: note, focus: focus, onSend: send)
                        .id(field)
                        // A new reply pushes the field down, under the keys: it
                        // comes back into view.
                        .onChange(of: view.rows.count) { if focus.wrappedValue { scroller?.scrollTo(field, anchor: .bottom) } }
                } else {
                    FeedRepliesView(readOnly: replies(view))
                }
                if let line = view.line {
                    Text(verbatim: line).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .onChange(of: view.rows.compactMap(\.did), initial: true) { _, dids in cx.caches.supporters.request(dids) }
        }
    }

    /// A reply's shape, so the field doesn't jump down when they land.
    private var placeholder: some View {
        LoadingRegion(label: ThreadRows.loading) {
            HStack(spacing: 10) {
                SkeletonBlock(height: 32, circle: true)
                SkeletonBlock(width: .share(0.6))
            }
        }
    }

    private func replies(_ view: ThreadRows.View) -> [FeedReply] {
        view.rows.map { row in
            let supports = cx.caches.supporters.isSupporter(row.did)
            return FeedReply(id: row.id, name: row.name, text: row.text, badge: supports ? AnyView(SupporterBadge(size: .xs)) : nil,
                             more: menu(row))
        }
    }

    private func menu(_ row: ThreadRows.Row) -> MoreMenu? {
        guard let person = row.person else { return nil }
        let report = row.report.flatMap {
            ReportItems.item(target: $0, viewerDid: cx.store.did, label: ThreadRows.reportLabel, services: services, router: router)
        }
        let items = [report, moderation?.blockItem(person)].compactMap(\.self)
        return items.isEmpty ? nil : MoreMenu(label: row.menuLabel, items: items)
    }

    private func send(_ words: String) {
        guard thread.model.reply(words) else { return }
        text = ""
        AccessibilityNotification.Announcement(ThreadRows.sent(online: cx.sync.online)).post()
    }
}
