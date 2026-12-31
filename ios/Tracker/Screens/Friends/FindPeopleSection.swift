// People to follow, right under "You don't follow anyone yet"
// (docs/ios/port/13-screens-social-you.md §2.9; `src/screens/friends/
// FindPeople.jsx`): a search by name or handle, each row with Follow.

import SwiftUI
import TrackerKit

struct FindPeopleSection: View {
    let search: ActorSearchModel
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @State private var text = ""

    var body: some View {
        let rows = PeopleSearch.rows(search.search, online: sync.online)
        VStack(alignment: .leading, spacing: Space.s3) {
            ConceptSearchField(label: PeopleSearch.finder, text: $text, prompt: PeopleSearch.prompt) {}
                .textInputAutocapitalization(.never)
            if !rows.people.isEmpty {
                ConceptList(label: PeopleSearch.list) {
                    ForEach(rows.people, id: \.did) { person in row(person) }
                }
            }
            if rows.failed, let words = rows.note {
                ReadFailed(words, busy: search.search.loading) { search.retry() }
            } else if let note = rows.note {
                Text(verbatim: note).type(.secondary).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.s1)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: PeopleSearch.finder))
        // Back from a profile the list is still there; a new field starts anew.
        .onChange(of: text, initial: true) { _, typed in search.type(typed) }
        // The failure's line says itself.
        .onChange(of: rows.failed ? nil : rows.spoken) { _, words in
            if let words { AccessibilityNotification.Announcement(words).post() }
        }
    }

    private func row(_ person: ActorSummary) -> some View {
        let named = PeopleSearch.named(person), isMe = person.did == store.did
        return ListRow(
            title: named.title, subtitle: named.handle, chevron: false,
            target: .perform { if isMe { router.openYou() } else { router.openProfile(person.did, hint: PeopleSearch.hint(person)) } }
        ) {
            Avatar(name: person.displayName.isEmpty ? person.handle : person.displayName, size: .s40, imageURL: person.avatarURL)
        } trailing: {
            if !isMe {
                FollowButton(did: person.did, name: named.title == "An account" ? nil : named.title, size: .sm, variant: .secondary)
            }
        }
    }
}
