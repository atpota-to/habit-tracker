// Editing your profile (docs/ios/port/13-screens-social-you.md §15.3;
// `src/hooks/useProfileDraft.js`): a name, a bio and two pictures over the
// saved ones, one Save, and the copy of Bluesky's. A field left alone follows
// the record when it lands later. First run's profile step ends here too.

import Foundation
import Observation

/// What is to become of one of the two pictures.
public enum ProfilePictureDraft: Sendable {
    case unchanged
    case picked(any PreparedImage)
    case remove

    public var isChanged: Bool { if case .unchanged = self { false } else { true } }
}

@MainActor @Observable public final class ProfileDraftModel {
    /// Saving, or copying Bluesky's.
    public private(set) var isBusy = false
    /// There is a Bluesky profile to copy, and none here yet.
    public var canImport: Bool { hasBluesky == cx.store.did && cx.store.did != nil && !effective.hasCustom }

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held = Draft()
    /// The account whose Bluesky profile was found.
    private var hasBluesky: String?

    /// What was typed and picked, and by whom: it is never saved to another
    /// account.
    private struct Draft {
        var did: String?
        /// As typed; nil while it follows the saved one.
        var name: String?, bio: String?
        var avatar = ProfilePictureDraft.unchanged, banner = ProfilePictureDraft.unchanged
    }

    public init(_ cx: SocialContext) { self.cx = cx }

    private var draft: Draft {
        get { held.did == cx.store.did ? held : Draft(did: cx.store.did) }
        set { held = newValue }
    }

    /// Your profile as it shows now.
    public var effective: EffectiveProfile {
        EffectiveProfile.resolve(cx.store.profile.map { ProfileValue(raw: $0.value) }, session: cx.me())
    }

    private var savedName: String {
        Analytics.truthyString(cx.store.profile?.value["displayName"]) ?? cx.me()?.displayName ?? ""
    }
    private var savedBio: String { Analytics.truthyString(cx.store.profile?.value["description"]) ?? "" }

    public var displayName: String {
        get { draft.name ?? savedName }
        set { draft.name = newValue }
    }
    public var description: String {
        get { draft.bio ?? savedBio }
        set { draft.bio = newValue }
    }
    public var avatar: ProfilePictureDraft {
        get { draft.avatar }
        set { draft.avatar = newValue }
    }
    public var banner: ProfilePictureDraft {
        get { draft.banner }
        set { draft.banner = newValue }
    }

    private var isNameChanged: Bool { !JSText.utf8Equal(displayName, savedName) }
    private var isBioChanged: Bool { !JSText.utf8Equal(description, savedBio) }
    public var isDirty: Bool { isNameChanged || isBioChanged || avatar.isChanged || banner.isChanged }
    /// A picture picked here has to be uploaded, which needs a connection.
    public var hasNewPicture: Bool {
        [avatar, banner].contains { if case .picked = $0 { true } else { false } }
    }

    private struct Probe: Equatable { var did: String? }

    /// Looks for a Bluesky profile once the store has loaded: before that it
    /// has nobody to ask as.
    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Probe? in
            guard let self, cx.store.status == .ready, !effective.hasCustom else { return nil }
            return Probe(did: cx.store.did)
        }) { [weak self] probe in
            guard let self, let did = probe?.did else {
                self?.reads.drop()
                return
            }
            reads.run(cx, { [store = cx.store] in await store.getBskyProfileRecord() != nil }) { [weak self] found in
                self?.hasBluesky = found ? did : nil
            }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
    }

    /// Uploads a new picture first, since only the record can wait for the
    /// connection, then writes what changed. A cleared field falls back to
    /// Bluesky's.
    ///
    /// - Returns: false when nothing was saved, which has been said.
    public func save() async -> Bool {
        guard !isBusy, let did = cx.store.did else { return false }
        isBusy = true
        defer { isBusy = false }
        let ticket = cx.ticket, name = isNameChanged ? displayName : nil, bio = isBioChanged ? description : nil
        let avatar = avatar, banner = banner
        do {
            var fields = RecordPatch()
            func words(_ key: String, _ typed: String?) {
                guard let typed = typed.map(JSText.trim) else { return }
                fields[key] = typed.isEmpty ? .remove : .set(.string(typed))
            }
            words("displayName", name)
            words("description", bio)
            for (key, draft) in [("avatar", avatar), ("banner", banner)] {
                switch draft {
                case .unchanged: break
                case .remove: fields[key] = .remove
                case .picked(let image): fields.set(key, try await Self.upload(image, as: did, cx.services))
                }
            }
            guard cx.holds(ticket) else { return false }
            guard await cx.store.saveProfile(fields).ok, cx.holds(ticket) else { return false }
            held = Draft(did: did)
            cx.toasts.push("Profile saved", .success, ttl: .milliseconds(2000))
            return true
        } catch {
            guard cx.holds(ticket) else { return false }
            let message = XRPCError(error).message
            cx.toasts.push(message.isEmpty ? "Couldn’t save your profile. Try again." : message, .error)
            return false
        }
    }

    /// Copies the Bluesky profile into this app's own.
    public func importFromBluesky() async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        defer { isBusy = false }
        let ticket = cx.ticket
        let result = await cx.store.importBskyProfile()
        guard cx.holds(ticket) else { return false }
        if result.ok {
            cx.toasts.push("Imported your Bluesky profile", .success)
            return true
        }
        // A refused write has already said why.
        if !result.refused { cx.toasts.push("No Bluesky profile to import", .info) }
        return false
    }

    private static func upload(_ image: any PreparedImage, as did: String, _ services: SocialServices) async throws -> BlobRef {
        try await ImageService.upload(image, through: services.agent(did))
    }

    // MARK: First run

    /// `commitOnboardingProfile`: writes what the profile step chose. It never
    /// stops first run: a picture that can't be sent leaves the words, and a
    /// refused write has said why.
    ///
    /// - Parameter bluesky: the Bluesky record, whose pictures an import keeps
    ///   unless another was picked.
    public static func commitOnboarding(_ cx: SocialContext, start: ProfileStart, words: ProfileWords, avatar: (any PreparedImage)? = nil,
                                        bluesky: JSONObject? = nil) async {
        guard start != .sync, let did = cx.store.did else { return }
        let ticket = cx.ticket
        var fields = RecordPatch()
        for (key, text) in [("displayName", words.displayName), ("description", words.description)] {
            let text = JSText.trim(text)
            if !text.isEmpty { fields[key] = .set(.string(text)) }
        }
        if let avatar {
            if let blob = try? await upload(avatar, as: did, cx.services) { fields.set("avatar", blob) }
        } else if start == .import, let theirs = bluesky?["avatar"], jsTruthy(theirs) {
            fields["avatar"] = .set(theirs)
        }
        if start == .import, let theirs = bluesky?["banner"], jsTruthy(theirs) { fields["banner"] = .set(theirs) }
        guard !fields.changes.isEmpty, cx.holds(ticket) else { return }
        await cx.store.saveProfile(fields)
    }
}
