// Edit profile, a sheet over You (docs/ios/port/13-screens-social-you.md §15;
// `src/screens/you/EditProfile.jsx`): your picture and banner, your name, a few
// words about you, and Import from Bluesky when there is a Bluesky profile to
// copy (a line and Try again when it couldn't be read). What is left empty
// falls back to Bluesky's, and the form says so where it applies.
//
// The words save offline; a picture is uploaded first, which needs a
// connection. Leaving with something unsaved asks.

import PhotosUI
import SwiftUI
import TrackerKit

struct EditProfileView: View {
    @Environment(\.social) private var social

    var body: some View {
        if let social { EditProfileForm(social) }
    }
}

private struct EditProfileForm: View {
    private let social: SocialContext
    @State private var draft: ProfileDraftModel
    /// "Save your profile?", whatever would take the sheet away.
    @State private var question = LeaveQuestion<Void>()
    @State private var isImporting = false
    /// A picked photo is being read; saved now, it would be left out.
    @State private var isReading = false
    @Environment(SyncStatus.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutMode) private var layout

    init(_ social: SocialContext) {
        self.social = social
        _draft = State(initialValue: ProfileDraftModel(social))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                form
                    .padding(.horizontal, layout == .phone ? Space.gutter : Space.s6)
                    .padding(.top, Space.s4)
                    .padding(.bottom, Space.s10)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(layout == .phone ? Palette.page : Palette.surface)
            .navigationTitle("Edit profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: leave).disabled(draft.isBusy).keyboardShortcut(.cancelAction)
                }
                ToolbarItem(placement: .confirmationAction) { save }
            }
        }
        .interactiveDismissDisabled(draft.isDirty || draft.isBusy)
        .onDismissAttempt { if !draft.isBusy { leave() } }
        .sheet(isPresented: Binding { question.isUp } set: { if !$0 { question.settle(false) } }) { unsaved }
        .asksBeforeLeaving(when: { draft.isDirty }) { await question.ask() }
        .onAppear { draft.start() }
        .onDisappear {
            draft.stop()
            question.settle(false)
        }
    }

    // MARK: The bar

    /// A new picture can't be sent now, and the words wait with it.
    private var isBlocked: Bool { !sync.online && draft.hasNewPicture }

    private var save: some View {
        Button {
            Task { if await keep() { dismiss() } }
        } label: {
            if draft.isBusy, !isImporting, !question.isUp {
                ProgressView().accessibilityLabel(Text(verbatim: "Saving"))
            } else {
                Text(verbatim: "Save").fontWeight(.bold)
            }
        }
        .disabled(!draft.isDirty || isBlocked || isReading || draft.isBusy)
    }

    private func keep() async -> Bool {
        guard draft.isDirty, !isBlocked, !isReading else { return false }
        return await draft.save()
    }

    // MARK: Leaving

    private func leave() {
        guard draft.isDirty else { return dismiss() }
        Task { if await question.ask() { dismiss() } }
    }

    private var unsaved: some View {
        ConfirmSheet(
            title: "Save your profile?",
            message: isBlocked
                ? "Your changes aren’t saved yet, and a new picture needs a connection to save." : "Your changes aren’t saved yet.",
            keep: ConfirmAnswer("Discard") { question.settle(true) },
            // One that fails says so, and leaves the choice there.
            confirm: ConfirmAnswer("Save", isDisabled: isBlocked) { if await keep() { question.settle(true) } }, busyLabel: "Saving",
            closeLabel: "Keep editing", onClose: { question.settle(false) })
    }

    // MARK: The form

    private var form: some View {
        let effective = draft.effective, session = social.me()
        let blueskyName = session?.displayName ?? ""
        return VStack(alignment: .leading, spacing: Space.s6) {
            if isBlocked {
                let words = "Saving a new picture needs a connection."
                ProfileNote(words, tone: Palette.ink3).saysOnAppear(words)
            }
            ProfilePictureField(
                kind: .avatar, draft: $draft.avatar, isReading: $isReading, saved: effective.avatarBlob, name: shownName,
                bluesky: effective.bskyAvatarUrl.flatMap(URL.init(string:)))
            ProfilePictureField(kind: .banner, draft: $draft.banner, isReading: $isReading, saved: effective.bannerBlob)
            if !sync.online {
                ProfileNote("You’re offline. A picture needs a connection to save. The rest saves now and syncs later.")
            }
            ConceptField(
                label: "Name", text: $draft.displayName,
                prompt: !blueskyName.isEmpty ? blueskyName : effective.handle.isEmpty ? nil : "@\(effective.handle)",
                hint: blueskyName.isEmpty ? "Leave it empty to show your handle." : "Leave it empty to use your Bluesky name.",
                maxLength: EffectiveProfile.displayNameMax)
                .textContentType(.name)
            ConceptTextArea(
                label: "About you", note: "optional", text: $draft.description,
                hint: (session?.description ?? "").isEmpty ? nil : "Leave it empty to use what your Bluesky profile says.",
                minLines: 4, maxLength: EffectiveProfile.bioMax, showCount: true)
            if draft.canImport || isImporting { bringIn }
            LoadNoticeView(notice: draft.isBlueskyUnread && sync.online ? Self.unread : nil,
                           onRetry: draft.lookForBluesky, busy: draft.isLookingForBluesky)
            PrivacyNote(kind: .public) { Text(verbatim: "Your profile is public, like a Bluesky profile.") }
        }
        // Read off the bar's Save too, so nothing is typed into a form on its way.
        .disabled(draft.isBusy && !isImporting)
    }

    private static let unread = LoadNotice(text: "Your Bluesky profile didn’t load.", retry: true, offline: false)

    private var bringIn: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Button("Import from Bluesky") {
                isImporting = true
                Task {
                    _ = await draft.importFromBluesky()
                    isImporting = false
                }
            }
            .buttonStyle(.concept(.secondary, size: .sm, busy: isImporting, busyLabel: "Importing"))
            .disabled(!sync.online || draft.isBusy)
            ProfileNote("Copies your Bluesky name, picture, banner and words about you here. You can still change them after.")
        }
    }

    /// Whose initials stand in for a picture: the name being typed, or what
    /// shows without one.
    private var shownName: String {
        let handle = draft.effective.handle
        return [JSText.trim(draft.displayName), social.me()?.displayName ?? "", handle].first { !$0.isEmpty } ?? DesignStrings.you
    }
}

// MARK: - A picture

/// Your picture or the banner: how it will look, Choose, and Remove or Keep.
private struct ProfilePictureField: View {
    enum Kind {
        case avatar, banner

        var label: String { self == .avatar ? "Picture" : "Banner" }
        var noun: String { self == .avatar ? "picture" : "banner" }
    }

    let kind: Kind
    @Binding var draft: ProfilePictureDraft
    @Binding var isReading: Bool
    /// The app profile's own. A Bluesky picture that shows without one isn't
    /// ours to remove.
    let saved: BlobRef?
    var name = ""
    var bluesky: URL?

    @State private var item: PhotosPickerItem?
    /// The pick, ready to draw.
    @State private var shown: UIImage?
    @State private var savedURL: URL?
    @AccessibilityFocusState private var isAtChoose: Bool
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel(kind.label)
                .frame(maxWidth: .infinity, alignment: .leading)
                .alsoCovers { [isRound = kind == .avatar] label in
                    let side = AvatarSize.s76.diameter
                    let size = isRound
                        ? CGSize(width: side, height: side)
                        : CGSize(width: label.width, height: min(label.width / Self.bannerRatio, Self.bannerHeight))
                    return CGRect(origin: CGPoint(x: label.minX, y: label.maxY + Space.s2), size: size)
                }
            if kind == .avatar {
                let side = textSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s3)) : AnyLayout(HStackLayout(spacing: Space.s4))
                side {
                    avatar
                    buttons
                }
            } else {
                VStack(alignment: .leading, spacing: Space.s3) {
                    banner
                    buttons
                }
            }
            if isRemoving, kind == .avatar, bluesky != nil { ProfileNote("Your Bluesky picture shows instead.") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: kind.label))
        .resolvesPicture(saved, to: $savedURL)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            // So that the same one can be picked again.
            item = nil
            Task { await read(picked) }
        }
    }

    private var isPicked: Bool { if case .picked = draft { true } else { false } }
    private var isRemoving: Bool { if case .remove = draft { true } else { false } }
    /// The saved one, or for your picture the Bluesky one that shows without it.
    private var current: URL? { isRemoving ? nil : saved == nil ? bluesky : savedURL ?? bluesky }

    // MARK: How it looks

    private nonisolated static let bannerRatio: CGFloat = 3
    private nonisolated static let bannerHeight: CGFloat = 160

    private var avatar: some View {
        Avatar(name: name, size: .s76, imageURL: isRemoving ? bluesky : current)
            .overlay {
                if isPicked, let shown {
                    picture(Image(uiImage: shown))
                        .frame(width: AvatarSize.s76.diameter, height: AvatarSize.s76.diameter)
                        .clipShape(.circle)
                }
            }
    }

    private var banner: some View {
        Palette.sunken
            .aspectRatio(Self.bannerRatio, contentMode: .fit)
            .frame(maxHeight: Self.bannerHeight)
            .frame(maxWidth: .infinity)
            .background(Palette.sunken)
            .overlay {
                if isPicked, let shown {
                    picture(Image(uiImage: shown))
                } else if let current {
                    RemoteImage(URLRequest(url: current)) { phase in
                        if case .success(let image) = phase { picture(image) } else { Palette.sunken }
                    }
                } else {
                    Text(verbatim: "No banner").type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
                }
            }
            .clipShape(.rounded(Radius.card))
            .accessibilityHidden(true)
    }

    private func picture(_ image: Image) -> some View {
        image.resizable().scaledToFill().accessibilityIgnoresInvertColors().accessibilityHidden(true)
    }

    // MARK: Its buttons

    private var buttons: some View {
        let choose = isPicked || current != nil ? "Choose another \(kind.noun)" : "Choose a \(kind.noun)"
        return FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
            PhotosPicker(selection: $item, matching: .images) { Text(verbatim: choose) }
            .buttonStyle(.concept(.secondary, size: .sm))
            .disabled(!sync.online)
            .accessibilityFocused($isAtChoose)
            if let second {
                Button(second.label, action: second.run).buttonStyle(.concept(.secondary, size: .sm))
            }
        }
    }

    private var second: (label: String, run: () -> Void)? {
        if isRemoving { return ("Keep the \(kind.noun)", { draft = .unchanged }) }
        if saved != nil { return ("Remove \(kind.noun)", { draft = .remove }) }
        guard isPicked else { return nil }
        // Only the pick goes, and this button with it.
        return ("Remove \(kind.noun)", {
            draft = .unchanged
            isAtChoose = true
        })
    }

    private func read(_ item: PhotosPickerItem) async {
        isReading = true
        defer { isReading = false }
        do {
            let file = try await ImagePrep.prepare(item)
            shown = UIImage(data: file.data)
            draft = .picked(file)
        } catch {
            // The library's own words are about the library.
            toasts.push(((error as? ImagePrep.Failure) ?? .unreadable).localizedDescription, .error)
        }
    }
}

/// A line under a part of the form, starting where the field labels do.
private struct ProfileNote: View {
    private let words: String
    private let tone: Color

    init(_ words: String, tone: Color = Palette.dim) {
        self.words = words
        self.tone = tone
    }

    var body: some View {
        Text(verbatim: words)
            .type(.caption, weight: .semibold)
            .foregroundStyle(tone)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Space.s1)
    }
}
