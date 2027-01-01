// A moderator's choice, carried out, with its toast and Undo (docs/ios/port/
// 28-moderation.md §6; `src/screens/moderation/moderate.js`; web D-61). The
// one way every moderator control acts: the menus' items, the confirm sheet,
// a taken-down page's button and the Moderation page.
//
// Over the network, never the outbox: a moderator's action either landed on
// the server or didn't, and the toast says which. The person isn't told.

import Foundation

@MainActor public struct ModeratorActions {
    public let store: ModeratorStore
    /// The moderator.
    public let did: String
    private let toasts: ToastCenter
    private let sync: SyncStatus

    public init(store: ModeratorStore, did: String, toasts: ToastCenter, sync: SyncStatus) {
        self.store = store
        self.did = did
        self.toasts = toasts
        self.sync = sync
    }

    /// What stands now, for this moderator; nothing while the queue held is
    /// another account's.
    public var index: StandingIndex { store.holds(did) ? store.index : .empty }

    private func fail(_ failure: ModeratorStore.Failure?) {
        toasts.push(Moderator.moderationFailure(status: failure?.status, code: failure?.code, online: sync.online), .error)
    }

    /// `runChoice`: do `choice` (`Moderator.moderatorChoices`) to `target`.
    /// Says what happened, with Undo: an action's Undo lifts it and puts its
    /// reports back; a lift's Undo does it again. True when it went through.
    @discardableResult public func run(_ choice: ModeratorChoice, on target: ReportTarget, undo: Bool = true) async -> Bool {
        let outcome = await store.apply(choice, to: target, as: did)
        guard outcome.ok else {
            fail(outcome.failure)
            return false
        }
        // Done already, by another moderator or from another device: this
        // press did nothing, so its toast has no Undo (an Undo would lift
        // THEIR action).
        if outcome.already {
            toasts.push(Moderator.alreadyWords(choice.key, outcome.action, target))
            return true
        }
        let words = Moderator.doneWords(choice.key, target)
        guard undo, let action = outcome.action else {
            toasts.push(words)
            return true
        }
        let again = choice.lift != nil
        toasts.push(words, ttl: ToastCenter.actionTTL, action: ToastAction(label: "Undo") {
            Task {
                let back = again ? await store.act(action.action, on: action.subject, as: did)
                    : await store.lift(action.id, as: did, reopen: true)
                if !back.ok { fail(back.failure) }
            }
        })
        return true
    }

    /// `runLift`: undo a standing action from a list of them (the Moderation
    /// page). True when it went through.
    @discardableResult public func lift(_ action: ModerationAction, person: PersonRef? = nil) async -> Bool {
        guard let key = ["hide": "show", "limit": "unlimit", "stop": "unstop"][action.action] else { return false }
        var target = action.subject
        target.handle = person?.handle
        target.name = person?.name
        return await run(ModeratorChoice(key: key, label: "", lift: action.id), on: target)
    }

    /// `runDismiss`: dismiss the open reports about `target`, which hides nothing.
    @discardableResult public func dismiss(_ target: ReportTarget) async -> Bool {
        await run(ModeratorChoice(key: "dismiss", label: Moderator.Words.dismiss, action: "dismiss"), on: target)
    }
}
