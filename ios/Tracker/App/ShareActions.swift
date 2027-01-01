// Links to share (docs/ios/port/13-screens-social-you.md §1.4;
// `src/screens/friends/share.js`): the app's invite, a profile's page, and the
// copy that says so. The invite opens through the web app's own `/s` page with
// your referral code in it, so someone who joins from one is credited to you. A
// profile's link is the profile's own address on the web, which has a preview
// of its own (web D-44).
//
// The system's sheet is SwiftUI's own: `ShareLink(item:)`, which says nothing
// when it is cancelled.

import SwiftUI
import TrackerKit
import UIKit

@MainActor struct ShareActions {
    private let links: AppLinks
    private let toasts: ToastCenter

    init(links: AppLinks, toasts: ToastCenter) {
        self.links = links
        self.toasts = toasts
    }

    init(config: AppConfig, toasts: ToastCenter) {
        self.init(links: AppLinks(origin: config.webAppURL?.absoluteString), toasts: toasts)
    }

    /// This build names a web app to link to; without one it offers no sharing (C-35).
    var isAvailable: Bool { !links.origin.isEmpty }

    /// `inviteLink`: the app's invite, with your referral code. nil where the
    /// build has no web app to open it.
    func inviteLink(_ session: BFFSessionInfo?) -> URL? {
        url([("kind", OGKind.referral.rawValue), ("title", "Track with me"), ("handle", Self.given(session?.handle)), ("to", "/")],
            ref: Self.code(session))
    }

    /// `profileLink`: someone's public page at its own address, by handle where
    /// there is one. nil where the build has no web app to open it.
    func profileLink(_ person: PersonRef) -> URL? {
        guard isAvailable else { return nil }
        return URL(string: links.buildAppLink(ref: nil, path: Paths.profilePath(Self.given(person.handle) ?? person.did)))
    }

    /// `copyLink`: puts it on the pasteboard and says so: "Link copied",
    /// "Invite link copied". Whether it did.
    @discardableResult
    func copyLink(_ url: URL?, what: String = "Link") -> Bool {
        guard let url else {
            toasts.push("Couldn’t copy the link", .error, ttl: .milliseconds(3000))
            return false
        }
        UIPasteboard.general.url = url
        Haptics.fire(.success)
        toasts.push("\(what) copied", .success, ttl: .milliseconds(3000))
        return true
    }

    private func url(_ params: [(String, String?)], ref: String?) -> URL? {
        isAvailable ? URL(string: links.shareURL(params, ref: ref)) : nil
    }

    /// `refOf`: your handle, else your DID.
    private static func code(_ session: BFFSessionInfo?) -> String? { given(session?.handle) ?? given(session?.did) }

    /// JavaScript's `||`: an empty one is none.
    private static func given(_ text: String?) -> String? { text.flatMap { $0.isEmpty ? nil : $0 } }
}
