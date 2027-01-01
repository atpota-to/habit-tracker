// The settings rows (docs/ios/port/13-screens-social-you.md §11;
// `src/screens/settings/SettingsRows.jsx`), Sign out under them: You's one
// list, and the Settings page's sections. A row's choices open in a sheet and
// apply at once.
//
//     SettingsRowsView(layout: .list, supporterInHead: true, handleInHead: true)     You
//     SettingsRowsView(layout: .sections, full: true)                                Settings

import CoreHaptics
import SwiftUI
import TrackerKit

struct SettingsRowsView: View {
    enum Arrangement {
        /// One list, for a page that heads it itself.
        case list
        /// Under headings, with About's lines.
        case sections
    }

    var layout = Arrangement.list
    /// Every row there is: the Settings page.
    var full = false
    /// The page's head wears the Supporter badge whenever you are one, so the
    /// Support row doesn't say it again.
    var supporterInHead = false
    /// The page's head prints your handle, so Sign out doesn't.
    var handleInHead = false

    @Environment(TrackerStore.self) private var store
    @Environment(SpaceStore.self) private var spaces
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(NotificationStore.self) private var notifications
    @Environment(OnboardingState.self) private var onboarding
    @Environment(SupportModel.self) private var support
    @Environment(SyncStatus.self) private var sync
    @Environment(ThemeController.self) private var theme
    @Environment(AuthSession.self) private var auth
    @Environment(AppRouter.self) private var router
    @Environment(LoadErrorCenter.self) private var loadErrors
    @Environment(\.services) private var services
    @Environment(\.social) private var social
    @Environment(\.storeClock) private var clock

    var body: some View {
        SettingRowSections(
            layout: layout, full: full, supporterInHead: supporterInHead, handleInHead: handleInHead,
            model: SettingsRowsViewModel(.init(
                store: store, spaces: spaces, device: device, notifications: notifications, onboarding: onboarding, support: support,
                sync: sync, theme: theme, auth: auth, router: router, loadErrors: loadErrors, config: services?.config, social: social,
                clock: clock)))
    }
}

private struct SettingRowSections: View {
    let layout: SettingsRowsView.Arrangement
    let full: Bool
    let supporterInHead: Bool
    let handleInHead: Bool
    @State private var model: SettingsRowsViewModel
    @AccessibilityFocusState private var focused: SettingsRows.RowID?
    @Environment(TrackerStore.self) private var store
    @Environment(SupportModel.self) private var support
    @Environment(SyncStatus.self) private var sync
    @Environment(\.hardwareKeyboard) private var keyboard
    @Environment(\.layoutMode) private var shell

    init(layout: SettingsRowsView.Arrangement, full: Bool, supporterInHead: Bool, handleInHead: Bool, model: SettingsRowsViewModel) {
        self.layout = layout
        self.full = full
        self.supporterInHead = supporterInHead
        self.handleInHead = handleInHead
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            MinuteClock { now in
                let rows = model.rows(page, now: now)
                switch layout {
                case .list: ConceptList(label: "Settings") { ForEach(rows, content: row) }
                case .sections: sections(rows)
                }
            }
            SignOutSection(handleInHead: handleInHead)
        }
        .onChange(of: store.pendingReferrer, initial: true) { _, referrer in model.follow(referrer) }
        .onAppear { support.readStatusTwice() }
        .task(id: sync.online) { await model.askGraph(page) }
        .task(id: sync.online) { await model.readEmail(page) }
        #if DEBUG
        .task {
            guard let row = PreviewSheet.setting else { return }
            // A sheet put up as the page slides in can be dropped, and who
            // invited you is read after the account.
            try? await Task.sleep(for: .seconds(1))
            for await isThere in Observations({ row != .referral || model.invite != nil }) where isThere { break }
            // Cut short by the page going, it is the next one's to open.
            guard !Task.isCancelled, PreviewSheet.setting != nil else { return }
            PreviewSheet.setting = nil
            model.press(row)
        }
        #endif
        .sheet(item: $model.sheet) { sheet in
            SettingSheet(sheet: sheet, email: model.email) {
                // The row that opened it has gone: the next one, not the page.
                focused = .invite
            }
        }
    }

    private var page: SettingsRowsViewModel.Page {
        .init(full: full, supporterInHead: supporterInHead, hasKeyboard: keyboard || shell == .desktop, canVibrate: Self.canVibrate)
    }

    private static let canVibrate = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private func sections(_ rows: [SettingsRows.Row]) -> some View {
        VStack(spacing: Space.s6) {
            ForEach(SettingsRows.sections(rows)) { section in
                SectionBlock(title: section.group.title) {
                    // The version comes before the last row of About's.
                    let under = section.rows.filter { $0.id == .acknowledgements }
                    ConceptList { ForEach(section.rows.filter { $0.id != .acknowledgements }, content: row) }
                    if section.group == .about {
                        AboutLine()
                        ConceptList { ForEach(under, content: row) }
                    }
                }
                .settingsPanel()
            }
        }
    }

    @ViewBuilder private func row(_ row: SettingsRows.Row) -> some View {
        let face = ListRow(
            title: row.title, value: row.value.isEmpty ? nil : ListRowValue(row.value),
            target: .perform { model.press(row.id) }, size: .sm, density: .setting
        )
        .link(isLegal(row))
        .accessibilityFocused($focused, equals: row.id)
        if let route = row.id.route {
            face.opens(route)
        } else {
            face
        }
    }

    private func isLegal(_ row: SettingsRows.Row) -> Bool {
        if case .legal = row.opens { true } else { false }
    }
}

/// The app's version. In a debug build, holding it down opens the design's own
/// gallery (10 §11).
private struct AboutLine: View {
    #if DEBUG
    @State private var showsGallery = false
    #endif

    var body: some View {
        let words = SettingsRows.versionLine(version: AppVersion.current.version, build: AppVersion.build)
        // Rethink Sans joins "(1)" into one circled figure; a joiner that
        // draws nothing keeps the three apart.
        let line = Text(verbatim: words.replacing("(", with: "(\u{200C}"))
            .accessibilityLabel(Text(verbatim: words))
            .type(.secondary, weight: .semibold)
            .foregroundStyle(Palette.dim)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(EdgeInsets(top: Space.s2, leading: 6, bottom: Space.s3, trailing: 6))
        #if DEBUG
        line
            .contentShape(.rect)
            .onLongPressGesture { showsGallery = true }
            .sheet(isPresented: $showsGallery) { DesignGallery().presentationSizing(.page) }
        #else
        line
        #endif
    }
}

/// What a row opens over the page.
private struct SettingSheet: View {
    let sheet: SettingsRowsViewModel.Sheet
    let email: EmailChoicesModel
    let onAnswered: () -> Void
    @Environment(ToastCenter.self) private var toasts
    @Environment(TrackerStore.self) private var store
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(ThemeController.self) private var theme
    @Environment(AuthSession.self) private var auth
    @Environment(\.services) private var services

    var body: some View {
        let preferences = store.preferences?.preferences
        switch sheet.row {
        case .pause: PauseCheckinsSheet(pause: sheet.pause)
        case .visibility:
            ChoiceSheet(
                title: "New trackers start as",
                description: YouSettings.visibilitySheetWords,
                options: YouSettings.visibilityChoices(),
                selection: saved(store.defaultVisibility) { await store.setDefaultVisibility($0.rawValue) })
        case .engagement: EngagementSheet()
        case .streak:
            ChoiceSheet(
                title: "Show my streak on my profile", options: YouSettings.streakChoices(),
                selection: saved(YouSettings.showStreakOf(preferences)) { await store.setShowStreak($0) }, note: YouSettings.streakHonestyFull)
        case .autoShare:
            ChoiceSheet(
                title: "Post to Bluesky as you log",
                description: "For every tracker at once. Each one chooses whether and when it posts.",
                options: YouSettings.autoShareChoices(),
                selection: saved(preferences?.effectiveAutoShareEnabled != false) { await store.setAutoShareEnabled($0) })
        case .theme:
            ChoiceSheet(
                title: "Theme", options: YouSettings.themeChoices(),
                selection: Binding { theme.choice } set: { choice in
                    theme.set(choice)
                    Task { await store.savePreferences(["theme": .set(.string(choice.rawValue))]) }
                })
        case .units: UnitsSheet()
        case .bskyGraph: BskyGraphSheet(store: store)
        case .keys:
            ChoiceSheet(
                title: "Keyboard shortcuts", description: "On this device only. They never fire while you type.",
                options: YouSettings.shortcutChoices(),
                selection: Binding { device.keyboardShortcuts } set: { device.setKeyboardShortcuts($0) })
        case .haptics:
            ChoiceSheet(
                title: "Vibrate on a tap", description: "A short buzz when you log, like or tick a step, where the device can.",
                options: [SettingChoice(true, "On", ""), SettingChoice(false, "Off", "")],
                selection: saved(preferences?.effectiveHaptics != false) { await store.setHaptics($0) })
        case .emailNews: emailSheet(.emailNews, .news, YouSettings.emailNewsChoices())
        case .emailNotify: emailSheet(.emailNotify, .notifications, YouSettings.emailNotificationChoices())
        case .data: YourDataSheet(again: sheet.again)
        case .agent:
            let identity = services?.identity
            AgentSheet(
                model: AgentSheetViewModel(store: store, handle: auth.session?.handle) { did in
                    try? await identity?.resolvePdsEndpoint(did).pdsEndpoint
                }, again: sheet.again)
        case .support: SupportSheet()
        case .referral: if let invite = sheet.invite { ReferralSheet(invite: invite, onAnswered: onAnswered) }
        default: EmptyView()
        }
    }

    /// One of the two email choices, which the server keeps, not a record.
    private func emailSheet(_ row: SettingsRows.RowID, _ key: EmailChoices.Key, _ options: [SettingChoice<Bool>]) -> some View {
        ChoiceSheet(
            title: row.title, description: YouSettings.emailSheetWords(email.choices?.email), options: options,
            selection: saved(email.choices?[key] == true) { on in
                if await !email.set(key, on) { toasts.push(YouSettings.emailChoiceFailed, .error) }
            })
    }

    /// A choice the account keeps: read from its record, and saved to it.
    private func saved<Value>(_ value: Value, _ save: @escaping @MainActor (Value) async -> Void) -> Binding<Value> {
        Binding { value } set: { next in Task { await save(next) } }
    }
}

/// Who can like and reply (§12.4; docs/MODERATION.md §2): nobody else reads
/// this default, only what each tracker says, so the sheet says how many don't
/// use it yet and can put it on them all.
private struct EngagementSheet: View {
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        let mode = YouSettings.engagementOf(store.preferences?.preferences)
        // Nobody can like one in a space, so those are neither counted nor changed.
        let targets = YouSettings.engagementTargets(store.trackers) { store.spaceOf($0) != nil }
        let others = targets.count(where: { $0.tracker.effectiveEngagement != mode })
        ChoiceSheet(
            title: "Who can like and reply", description: YouSettings.engagementSheetWords, options: YouSettings.engagementChoices(),
            selection: Binding { mode } set: { next in Task { await store.setDefaultEngagement(next.rawValue) } }
        ) {
            if others > 0 {
                VStack(alignment: .leading, spacing: Space.s2) {
                    Button("Use it for all \(JSFormat.pluralize(targets.count, "tracker"))") {
                        let changed = store.applyEngagementToAll(mode.rawValue) { store.spaceOf($0) == nil }
                        toasts.push(YouSettings.engagementAppliedWords(mode, changed))
                    }
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .padding(.horizontal, 6)
                    SheetNote(
                        (others == targets.count ? "None of them use it yet" : "\(others) of them \(others == 1 ? "uses" : "use") something else now")
                            + ". This replaces what each one says; likes and replies they already have stay.")
                }
            }
        }
    }
}
