// Who hears of an account change, and when (docs/ios/port/02-store.md §3.10;
// 00-conventions.md C-129, C-197): the one way any part of the app learns that
// the account you're in has changed. Each part holds a place in one order, and
// each is waited for before the next.
//
// A part that keeps anything per account puts its handler here, in
// `AppContainer`, and watches no DID of its own.

import Foundation
import TrackerKit

@MainActor final class AccountChangeHub {
    /// The order. A place nothing holds yet is passed over.
    enum Place: Int, CaseIterable {
        /// What a widget or an intent asked for goes in as the account left (21 §3.5).
        case intentInbox
        /// The shell starts over (11 §2.1).
        case shell
        /// Widgets, Spotlight, donations and the Live Activity (21 §3.5).
        case glance
        /// Notifications (03 §3.9).
        case reminders
        /// Apple Health's links (20 §7.3, 25 §7).
        case health
        /// Foundation Models' kept text (22 §11.0).
        case intelligence
        /// The subscription (24 §6.7).
        case support
        /// What other people's pages keep (13 §1.3).
        case social
    }

    private var handlers: [Place: any AccountChangeHandler] = [:]

    subscript(place: Place) -> (any AccountChangeHandler)? {
        get { handlers[place] }
        set { handlers[place] = newValue }
    }

    func attach(to signOut: StoreSignOut) {
        signOut.leaving = { [self] did, why in
            for place in Place.allCases { await handlers[place]?.leaving(did, why) }
        }
        signOut.arrived = { [self] did in
            for place in Place.allCases { await handlers[place]?.arrived(did) }
        }
        signOut.stillHolds = { [self] did in
            var isHeld = false
            for place in Place.allCases where await handlers[place]?.stillHolds(did) == true { isHeld = true }
            return isHeld
        }
    }
}

/// The shell's part: what the web's reload does to it. The next account's goals
/// and level are only where they stand. The files made for the share sheet go
/// with whoever made them, and so do the pictures seen once an account is
/// signed out of here. A queue that couldn't be read once goes with an account
/// whose data is deleted.
@MainActor final class ShellAccountHandler: AccountChangeHandler {
    private let router: AppRouter
    private let watchers: AppWatchers
    private let images: URLSession
    /// nil where the app keeps none.
    private let files: StoreFiles?
    /// Whether nobody but this account has signed in on this device.
    private let isAlone: @MainActor (_ did: String) async -> Bool
    /// Where the pages it was at are kept.
    private let places: () -> any KeyValueStore
    /// Those of whom a queue set aside couldn't be taken off this device.
    private var kept: Set<String> = []

    init(router: AppRouter, watchers: AppWatchers, images: URLSession, files: StoreFiles? = nil,
         isAlone: @escaping @MainActor (_ did: String) async -> Bool = { _ in false }, places: @escaping () -> any KeyValueStore) {
        self.router = router
        self.watchers = watchers
        self.images = images
        self.files = files
        self.isAlone = isAlone
        self.places = places
    }

    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
        ExportFile.clearSent()
        if why != .switched { ImageSession.forgetSeen(images) }
        if why.isErased {
            KeptPlaces.forget(did, in: places())
            if let files {
                if files.eraseSetAside(of: did, isAlone: await isAlone(did)) { kept.remove(did) } else { kept.insert(did) }
            }
        }
        guard why.isInUse else { return }
        router.startOver()
        watchers.startOver()
    }

    func stillHolds(_ did: String) async -> Bool { kept.contains(did) || KeptPlaces.areKept(of: did, in: places()) }
}

/// What a widget or an intent asked for goes in as the account that asked.
@MainActor final class InboxAccountHandler: AccountChangeHandler {
    private let inbox: IntentInbox
    private let donations: IntentDonations

    init(_ inbox: IntentInbox, _ donations: IntentDonations) {
        self.inbox = inbox
        self.donations = donations
    }

    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
        // What an account asked for that is being deleted is never done.
        if why.isErased { return inbox.drop(did) }
        if why != .forgotten { donations.withoutDonating { inbox.drain() } }
    }

    func stillHolds(_ did: String) async -> Bool { inbox.holds(did) }
}

/// Apple Health's part: what an account's trackers read, and what was agreed,
/// go with it, and its figures here. The next account's are asked for at once.
@MainActor final class HealthAccountHandler: AccountChangeHandler {
    private let store: TrackerStore
    /// nil in a sample account, which saves nothing there.
    private let sync: HealthSync?
    /// Whether nobody but this account has signed in on this device.
    private let isAlone: @MainActor (_ did: String) async -> Bool
    /// Those of whom something couldn't be taken off this device.
    private var kept: Set<String> = []

    init(_ store: TrackerStore, _ sync: HealthSync? = nil, isAlone: @escaping @MainActor (_ did: String) async -> Bool = { _ in false }) {
        self.store = store
        self.sync = sync
        self.isAlone = isAlone
    }

    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
        if why.isErased {
            let isAlone = await isAlone(did)
            var isGone = store.eraseHealth(did: did, isAlone: isAlone)
            do {
                try await sync?.forgetSaved(ofAccount: did, isAlone: isAlone)
            } catch {
                isGone = false
            }
            if isGone { kept.remove(did) } else { kept.insert(did) }
        } else if why != .switched {
            store.forgetHealth(did: did)
        }
    }

    func stillHolds(_ did: String) async -> Bool { kept.contains(did) }

    func arrived(_ did: String) async {
        let store = store
        Task { await store.reconcileRecentDays() }
    }
}

/// The subscription's part. This Apple Account's is read again for whoever
/// arrives, and nobody waits for the App Store.
@MainActor final class SupportAccountHandler: AccountChangeHandler {
    private let support: SupportModel
    private let appStore: AppStoreSupport

    init(_ support: SupportModel, _ appStore: AppStoreSupport) {
        self.support = support
        self.appStore = appStore
    }

    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
        if why != .switched { support.forgetToken(of: did) }
    }

    func arrived(_ did: String) async {
        support.accountChanged(to: did)
        Task { await appStore.refresh() }
    }
}
