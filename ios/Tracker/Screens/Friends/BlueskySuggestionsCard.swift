// "You follow them on Bluesky" (docs/ios/port/13-screens-social-you.md §2.11;
// `src/screens/friends/BlueskyCard.jsx`; DD5, the rail's last): people you
// follow there who track in public here and whom you don't follow yet. Nothing
// is drawn while there is nobody to show, or while that can't be known.

import SwiftUI
import TrackerKit

struct BlueskySuggestionsCard: View {
    let model: BlueskySuggestionsModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        let people = model.people
        if !people.isEmpty {
            ConceptCard(title: "You follow them on Bluesky", pad: .list) {
                ConceptList(label: "People you follow on Bluesky") {
                    ForEach(people, id: \.did) { person in row(person) }
                }
            }
        }
    }

    private func row(_ person: BlueskySuggestion) -> some View {
        let name = !person.displayName.isEmpty ? person.displayName : person.handle.isEmpty ? "An account" : "@\(person.handle)"
        let hint = PersonRef(did: person.did, handle: person.handle, name: person.displayName, avatar: person.avatar)
        return ListRow(
            title: name, subtitle: person.line, chevron: false, target: .perform { router.openProfile(person.did, hint: hint) }, size: .md
        ) {
            Avatar(name: person.displayName.isEmpty ? person.handle : person.displayName, size: .s36,
                   imageURL: person.avatar.isEmpty ? nil : URL(string: person.avatar))
        } trailing: {
            FollowButton(did: person.did, name: name, size: .sm, variant: .secondary)
        }
    }
}
