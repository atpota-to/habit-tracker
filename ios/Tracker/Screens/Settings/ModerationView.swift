// A moderator's page (docs/ios/port/28-moderation.md §7;
// `src/screens/settings/Moderation.jsx`; web D-65): the open reports grouped
// by what they are about, what is hidden or kept off feeds with the way to
// undo each, and the log of what every moderator did. For a moderator alone:
// the row that opens it is drawn only for one, and the server refuses anyone
// else whatever is drawn. Nothing here is kept on the device, and nobody is
// told they were reported, hidden or kept off feeds.

import SwiftUI
import TrackerKit

struct ModerationView: View {
    @Environment(\.social) private var social
    @AsModerator private var staff

    var body: some View {
        ScreenScaffold(Moderator.row, isRoot: false) {
            if let staff, let social {
                ModerationQueue(staff: staff, social: social)
            } else {
                EmptyState(title: "This page is for moderators", message: "This account isn’t one.", icon: .lock)
            }
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}

private struct ModerationQueue: View {
    let staff: ModeratorHandle
    @State private var people: PeopleNamesModel
    @State private var view = "reports"
    @State private var isReadingAgain = false
    /// The group whose sheet is up, by its key.
    @State private var openKey: String?
    @State private var lifting: String?
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock

    init(staff: ModeratorHandle, social: SocialContext) {
        self.staff = staff
        let queue = staff.actions.store
        _people = State(initialValue: PeopleNamesModel(social) { Self.dids(queue) })
    }

    private var queue: ModeratorStore { staff.actions.store }

    /// Everyone the page names: whose things, who reported, who acted.
    private static func dids(_ queue: ModeratorStore) -> [String] {
        var all: [String] = []
        for group in Moderator.reportGroups(queue.reports) {
            all.append(group.subject.did)
            all += group.reports.compactMap(\.reporter)
        }
        for action in queue.standing + queue.log {
            all.append(action.did)
            if let by = action.by, by != "deleted" { all.append(by) }
        }
        var seen = Set<String>()
        return Array(all.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(200))
    }

    var body: some View {
        Group {
            if !queue.holds(staff.did) || queue.status == .idle || queue.status == .loading {
                LoadingRegion(label: "Loading the reports") {
                    VStack(spacing: 0) {
                        SkeletonRow()
                        SkeletonRow()
                    }
                    .settingsPanel()
                }
            } else if queue.status == .error {
                unread
            } else {
                loaded
            }
        }
        .task { await queue.ensure(as: staff.did) }
        .onAppear { people.start() }
        .onDisappear { people.stop() }
    }

    // MARK: It didn't load

    @ViewBuilder private var unread: some View {
        let unset = queue.error?.code == "not_configured"
        EmptyState(
            title: unset ? "Moderation isn’t set up yet" : "The reports didn’t load",
            message: unset ? "The server has nowhere to keep it yet."
                : sync.online ? "Check the connection and try again." : "They load when you’re back online.",
            icon: .alert, live: true
        ) {
            if sync.online, !unset {
                Button("Try again") { readAgain() }.buttonStyle(.concept(.secondary, busy: isReadingAgain, busyLabel: "Loading"))
            }
        }
    }

    private func readAgain() {
        guard !isReadingAgain else { return }
        isReadingAgain = true
        Task {
            await queue.refresh(as: staff.did)
            isReadingAgain = false
        }
    }

    // MARK: The three views

    @ViewBuilder private var loaded: some View {
        let groups = Moderator.reportGroups(queue.reports)
        VStack(alignment: .leading, spacing: Space.s4) {
            // How many wait, the figure Settings' row says, not how many rows they make.
            Segmented(
                kind: .filter,
                items: Moderator.views.map { item in
                    SegmentItem(value: item.value, title: item.value == "reports" && !queue.reports.isEmpty
                        ? "\(item.label) \(queue.reports.count)" : item.label)
                },
                selection: view, onChange: { view = $0 }, label: "Show")
            // A later read that failed keeps what was held, and says it is not fresh.
            if queue.error != nil {
                SheetNote("This couldn’t be read again just now. What’s here is from the last time it loaded.")
            }
            switch view {
            case "hidden": standing
            case "log": log
            default: reports(groups)
            }
            SheetNote(Moderator.note)
        }
        .sheet(isPresented: Binding(get: { group(groups) != nil }, set: { if !$0 { openKey = nil } })) {
            if let group = group(groups) {
                ReportGroupSheet(group: group, staff: staff, person: person(group.subject.did), excerpt: queue.excerpts[group.subject.uri ?? ""],
                                 reporter: person, day: day, open: { open(group.subject.type, did: group.subject.did, uri: group.subject.uri) },
                                 close: { openKey = nil })
            }
        }
    }

    private func group(_ groups: [ReportGroup]) -> ReportGroup? { openKey.flatMap { key in groups.first { $0.key == key } } }

    @ViewBuilder private func reports(_ groups: [ReportGroup]) -> some View {
        if groups.isEmpty {
            empty("reports", .flag)
        } else {
            ConceptList(label: "Open reports") {
                ForEach(groups) { group in
                    let words = Moderator.groupRow(group, person: person(group.subject.did), excerpt: queue.excerpts[group.subject.uri ?? ""])
                    ListRow(title: words.title, subtitle: words.subtitle.isEmpty ? nil : words.subtitle, value: ListRowValue(words.value),
                            target: .perform { openKey = group.key }) { face(group.subject.did) }
                }
            }
            .settingsPanel()
        }
    }

    @ViewBuilder private var standing: some View {
        let lists = Moderator.standingLists(queue.standing)
        if lists.accounts.isEmpty, lists.records.isEmpty {
            empty("hidden", .eyeOff)
        } else {
            VStack(alignment: .leading, spacing: Space.s6) {
                if !lists.accounts.isEmpty { standingSection("Accounts", lists.accounts) }
                if !lists.records.isEmpty { standingSection("Hidden for everyone", lists.records) }
            }
        }
    }

    private func standingSection(_ title: String, _ actions: [ModerationAction]) -> some View {
        SectionBlock(title: title) {
            ConceptList(label: title) { ForEach(actions, content: standingRow) }.settingsPanel()
        }
    }

    private func standingRow(_ action: ModerationAction) -> some View {
        let who = person(action.did)
        let title = Moderator.subjectTitle(type: action.type, uri: action.uri, who)
        let line = action.uri.map { Moderator.excerptLine(queue.excerpts[$0]) } ?? Moderator.standingWords(action.action)
        let words = Moderator.liftWords(action.action)
        return ListRow(title: title, subtitle: [line, day(action.at)].filter { !$0.isEmpty }.joined(separator: " · "),
                       target: .perform { open(action.type, did: action.did, uri: action.uri) }) {
            face(action.did)
        } trailing: {
            Button(words) { lift(action, who) }
                .buttonStyle(.concept(.secondary, size: .sm, busy: lifting == action.id))
                .accessibilityLabel(Text(verbatim: "\(words): \(title)"))
        }
    }

    private func lift(_ action: ModerationAction, _ who: PersonRef) {
        guard lifting == nil else { return }
        lifting = action.id
        Task {
            await staff.actions.lift(action, person: who)
            lifting = nil
        }
    }

    @ViewBuilder private var log: some View {
        if queue.log.isEmpty {
            empty("log", .noteDoc)
        } else {
            ConceptList(label: "What moderators did") {
                ForEach(queue.log) { action in
                    let words = Moderator.logRow(action, person: person(action.did), by: action.by.flatMap { $0 == "deleted" ? nil : person($0) },
                                                 day: day(action.at), liftedDay: day(action.liftedAt))
                    ListRow(title: words.title, subtitle: words.subtitle.isEmpty ? nil : words.subtitle, chevron: false)
                }
            }
            .settingsPanel()
        }
    }

    @ViewBuilder private func empty(_ key: String, _ icon: ConceptIcon) -> some View {
        if let words = Moderator.empty[key] { EmptyState(title: words.title, message: words.line, icon: icon) }
    }

    // MARK: Who and when

    private func person(_ did: String) -> PersonRef {
        let known = people.person(did)
        return PersonRef(did: did, handle: known.handle.isEmpty ? nil : known.handle, name: known.displayName.isEmpty ? nil : known.displayName)
    }

    private func face(_ did: String) -> some View {
        let known = people.person(did)
        return Avatar(name: known.displayName.isEmpty ? known.handle : known.displayName, size: .s40, imageURL: URL(string: known.avatar))
    }

    /// "31 Oct"; nothing for a moment that can't be read.
    private func day(_ iso: String?) -> String {
        guard let iso, !iso.isEmpty, let date = JSDate.parse(iso, cal: clock.cal) else { return "" }
        return DateWords(locale: clock.locale, cal: clock.cal).string(date, .monthDayShort)
    }

    /// The thing itself, as anyone with its link opens it: a moderator sees
    /// what stands in its place, with the button that undoes it.
    private func open(_ type: String, did: String, uri: String?) {
        // What can't be hidden has no page of its own to open here (a record
        // in a space, an address that names none): its account's profile.
        guard let uri, !uri.isEmpty, Moderator.canHide(type: type, did: did, uri: uri) else {
            _ = router.openProfile(did)
            return
        }
        switch type {
        case ReportType.entry.rawValue: _ = router.openActivity(uri)
        case ReportType.tracker.rawValue: _ = router.openTracker(uri)
        case ReportType.challenge.rawValue: _ = router.openChallenge(uri)
        default: _ = router.openProfile(did)
        }
    }
}

/// A group of reports: who sent what, and what to do about it.
private struct ReportGroupSheet: View {
    let group: ReportGroup
    let staff: ModeratorHandle
    let person: PersonRef
    let excerpt: ModerationExcerpt?
    let reporter: (String) -> PersonRef
    let day: (String?) -> String
    let open: () -> Void
    let close: () -> Void
    /// The key of the choice being carried out.
    @State private var busy: String?
    @Environment(AppRouter.self) private var router

    private var target: ReportTarget {
        ReportTarget(type: group.subject.type, did: group.subject.did, uri: group.subject.uri, collection: group.subject.collection,
                     handle: person.handle, name: person.name)
    }

    private var account: ReportTarget {
        ReportTarget(type: ReportType.account.rawValue, did: group.subject.did, handle: person.handle, name: person.name)
    }

    var body: some View {
        let line = Moderator.excerptLine(excerpt, max: 280)
        // A report may be about a record that can't be hidden (one in a
        // space, or another app's): its reports are dismissed, and its
        // account can still be acted on.
        let hideable = Moderator.canHide(group.subject)
        // Feedback (web D-61) is another app's record, reported through the
        // same sheet: the index can't hide it, its own board can.
        let onBoard = Moderator.feedbackSubject(group.subject) != nil
        // A record's own choice, then the account's two levels, named.
        let choices = (hideable ? Moderator.moderatorChoices(target, staff.index, account: false) : [])
            + Moderator.moderatorChoices(account, staff.index, named: true)
        SheetScaffold(title: Moderator.subjectTitle(group.subject, person), description: line.isEmpty ? nil : line, onClose: close) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ConceptList(label: Moderator.reportsCount(group.count)) {
                    ForEach(group.reports) { report in
                        let words = Moderator.reportLine(report, reporter: report.reporter.map(reporter), day: day(report.at))
                        ListRow(title: words.title, subtitle: words.subtitle.isEmpty ? nil : words.subtitle, chevron: false)
                    }
                }
                VStack(spacing: Space.s2) {
                    ForEach(choices, id: \.key) { choice in
                        Button(choice.label) { run(choice) }.buttonStyle(.concept(.secondary, full: true, busy: busy == choice.key))
                    }
                    if onBoard { SheetNote(Moderator.feedbackElsewhere) }
                    Button(hideable ? "Open it" : "Open their profile") {
                        close()
                        open()
                    }
                    .buttonStyle(.concept(.text, full: true))
                }
            }
        } footer: {
            Button("\(Moderator.Words.dismiss) \(Moderator.reportsCount(group.count))") { dismiss() }
                .buttonStyle(.concept(.secondary, full: true, busy: busy == "dismiss"))
        }
        .interactiveDismissDisabled(busy != nil)
    }

    private func run(_ choice: ModeratorChoice) {
        guard busy == nil else { return }
        // Keep off feeds and Stop showing ask first, in a sheet of their own.
        if choice.confirm {
            close()
            router.overlays.openModerate(account, choice)
            return
        }
        busy = choice.key
        Task {
            let done = await staff.actions.run(choice, on: choice.action == "hide" || choice.key == "show" ? target : account)
            busy = nil
            if done { close() }
        }
    }

    private func dismiss() {
        guard busy == nil else { return }
        busy = "dismiss"
        Task {
            let done = await staff.actions.dismiss(target)
            busy = nil
            if done { close() }
        }
    }
}
