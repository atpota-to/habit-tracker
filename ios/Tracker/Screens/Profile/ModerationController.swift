// Block and report for any screen that shows someone else's things
// (docs/ios/port/13-screens-social-you.md §3.3, §3.5;
// `src/screens/profile/Moderation.jsx`). The screen holds one, puts its items
// in the More menus, and draws its question:
//
//     @State private var moderation = ModerationController()
//     …
//     MoreMenu(label: "More: block Mira", items: [moderation.blockItem(mira)])
//     …
//     .moderation(moderation)

import SwiftUI
import TrackerKit

@MainActor @Observable final class ModerationController {
    /// Whom the confirm is asking about.
    var asking: Asked?

    struct Asked: Identifiable {
        let id = UUID()
        let person: PersonRef
        /// What asked stays on the screen after.
        var staying = false
    }

    /// Asks before blocking them.
    ///
    /// - Parameter staying: `BlockWithUndo.block`'s.
    func block(_ person: PersonRef, staying: Bool = false) {
        guard let did = person.did, !did.isEmpty else { return }
        asking = Asked(person: person, staying: staying)
    }

    /// Opens the report sheet, over whatever is up.
    func report(_ target: ReportTarget, router: AppRouter) {
        guard let did = target.did, !did.isEmpty else { return }
        router.overlays.openReport(target)
    }

    /// "Block Mira", for a More menu.
    func blockItem(_ person: PersonRef, separated: Bool = false, staying: Bool = false) -> MenuItem {
        MenuItem(title: "Block \(Moderation.personWords(person))", icon: .block, separated: separated) { self.block(person, staying: staying) }
    }
}

/// "Block Mira?", and what a block does.
struct BlockConfirmSheet: View {
    let person: PersonRef
    var staying = false
    let close: () -> Void
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        ConfirmSheet(
            title: "Block \(Moderation.personWords(person))?", message: BlockWithUndo.line(person, store: store),
            keep: ConfirmAnswer("Cancel") { close() },
            confirm: ConfirmAnswer("Block") {
                close()
                BlockWithUndo.block(person, staying: staying, store: store, toasts: toasts)
            })
    }
}

extension View {
    /// Draws the controller's question over this screen.
    func moderation(_ controller: ModerationController) -> some View {
        modifier(DrawsModeration(controller: controller))
    }
}

private struct DrawsModeration: ViewModifier {
    @Bindable var controller: ModerationController

    func body(content: Content) -> some View {
        content.sheet(item: $controller.asking) { asked in
            BlockConfirmSheet(person: asked.person, staying: asked.staying) { controller.asking = nil }
        }
    }
}

#if DEBUG
#Preview("BlockConfirmSheet") {
    Color.clear.sheet(isPresented: .constant(true)) {
        BlockConfirmSheet(person: PersonRef(did: "did:plc:mira", handle: "miraokafor.bsky.social", name: "Mira Okafor")) {}
    }
    .appEnvironment(.preview())
}
#endif
