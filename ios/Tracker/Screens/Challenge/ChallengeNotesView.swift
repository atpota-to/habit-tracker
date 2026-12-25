// A challenge's notes (docs/ios/port/13-screens-social-you.md §7.3;
// `src/screens/challenge/Notes.jsx`): the comments on it, oldest first, with
// room for yours once you are in it. A group's stay in its space.

import SwiftUI
import TrackerKit

struct ChallengeNotesView: View {
    let model: ChallengePageModel
    let facts: ChallengePage.Facts
    let now: Date
    let scroller: ScrollViewProxy
    @State private var text = ""
    @State private var moderation = ModerationController()
    @FocusState private var isWriting: Bool
    private static let field = "notes"
    @Environment(\.layoutMode) private var layout
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.storeClock) private var clock
    @Environment(\.services) private var services
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let section = ChallengePage.notes(facts, now: now, cal: clock.cal), notes = model.notes
        if section.canPost || !notes.notes.isEmpty || notes.hasFailed {
            ChallengeSection(title: "Notes") {
                VStack(alignment: .leading, spacing: Space.s2) {
                    if notes.hasFailed {
                        ReadFailed(ChallengePage.notesFailed.online, offline: ChallengePage.notesFailed.offline, busy: notes.isRetrying) {
                            notes.retry()
                        }
                        .frame(minHeight: Size.target)
                    } else if notes.isLoading, section.canPost {
                        placeholder
                    }
                    if section.canPost {
                        FeedRepliesView(
                            replies: rows, text: $text, fieldLabel: ChallengePage.noteField, sendLabel: ChallengePage.notePost,
                            note: section.fieldNote.isEmpty ? nil : section.fieldNote, groupLabel: "", focus: $isWriting, onSend: send)
                            .id(Self.field)
                            // A new note pushes the field down: it comes back into view.
                            .onChange(of: notes.notes.count) { if isWriting { scroller.scrollTo(Self.field, anchor: .bottom) } }
                    } else {
                        FeedRepliesView(readOnly: rows, groupLabel: "")
                        if !section.line.isEmpty {
                            Text(verbatim: section.line).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, layout == .phone ? Space.s1 : 0)
                .padding(.horizontal, layout == .phone ? 6 : 0)
            }
            .moderation(moderation)
        }
    }

    /// A note's shape, so the field doesn't jump down when they land.
    private var placeholder: some View {
        LoadingRegion(label: ChallengePage.notesLoading) {
            HStack(spacing: 10) {
                SkeletonBlock(height: 32, circle: true)
                SkeletonBlock(width: .share(0.6))
            }
        }
    }

    private var rows: [FeedReply] {
        model.notes.notes.map { note in
            let author = model.author(note), name = GroupsNotes.noteAuthor(note, displayName: author.displayName, handle: author.handle, space: facts.inSpace)
            // Yours is "You", with your own initials.
            let mine = author.displayName.isEmpty ? author.handle : author.displayName
            return FeedReply(id: note.id, name: name, initials: note.mine && !mine.isEmpty ? A11yText.initials(of: mine) : nil, text: note.text,
                             more: menu(note, author))
        }
    }

    private func menu(_ note: ChallengeNote, _ author: BskyProfile) -> MoreMenu? {
        guard !note.mine, !isSignedOut, let did = note.did, did != store.did else { return nil }
        let person = PersonRef(did: did, handle: author.handle.isEmpty ? nil : author.handle, name: author.displayName.isEmpty ? nil : author.displayName)
        let target = ReportTarget(type: ReportType.comment.rawValue, did: did, uri: note.uri, collection: TrackerCollection.comment.nsid,
                                  handle: person.handle, name: person.name, label: note.text, noun: "note")
        let report = ReportItems.item(target: target, viewerDid: store.did, label: ChallengePage.noteReport, services: services, router: router)
        return MoreMenu(label: ChallengePage.noteMenu(Moderation.personWords(person)), items: [report, moderation.blockItem(person)].compactMap(\.self))
    }

    private func send(_ words: String) {
        if model.notes.post(words) { text = "" }
    }
}
