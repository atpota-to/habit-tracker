// An app-wide sheet or a toast from the launch arguments, over whatever page
// the run opens on, so each can be looked at before the screen that opens it
// is built, and from a UI test:
//
//     -sheet compose            a tracker's post
//     -sheet compose:first      its first, offered as a preview
//     -sheet compose:mentions   a challenge's invite, to people found and not
//     -sheet compose:long       over the limit
//     -sheet add                the one behind the tab bar's plus
//     -sheet log  log:Run  report  import:Running  accounts  accounts:add  library:Books
//     -sheet log:Run/2026-10-10       that day's
//     -sheet import:Running -upload <path>[,<path>…]   the import sheet over these files of the Mac's (`--upload`)
//     -sheet "log:Garden log/edit"    History's Edit, on its newest entry
//     -sheet setting:support          a settings row's own, on `/settings` or `/profile`
//     -sheet library:Books/Piranesi   that book, or a film in the diary or on
//                                     the watchlist
//     -sheet group:longrun/rules      an Atmosphere Group's page, and that
//                                     sheet over it once the page offers it
//     -toast "Mood: Good"       with Undo;  -toast error  ;  -toast three

#if DEBUG
import SwiftUI
import TrackerKit

@MainActor enum PreviewSheet {
    /// Opens what this launch asks for, once the account is in.
    static func open(in container: AppContainer, arguments: [String] = ProcessInfo.processInfo.arguments) async {
        let sheet = value("-sheet", in: arguments), toast = value("-toast", in: arguments)
        guard sheet != nil || toast != nil else { return }
        // The log sheet's own list says when there is nothing in the account, or
        // that it hasn't come, and the plus's has what can be started.
        for await isReady in Observations({
            container.router.phase == .ready && (sheet == "log" || sheet == "add" || !container.store.trackers.isEmpty)
        }) where isReady { break }
        if let sheet {
            let parts = sheet.split(separator: ":", maxSplits: 1).map(String.init)
            present(parts[0], parts.count > 1 ? parts[1] : nil, in: container)
        }
        if let toast { say(toast, container.toasts) }
    }

    /// The files the import sheet opens on, as if they had been picked.
    static var uploads = (value("-upload", in: ProcessInfo.processInfo.arguments) ?? "").split(separator: ",").map { URL(filePath: String($0)) }

    /// The settings row whose sheet the page of rows opens on. Whoever opens it
    /// puts this back to nil.
    static var setting = value("-sheet", in: ProcessInfo.processInfo.arguments).flatMap { sheet in
        SettingsRows.RowID.allCases.first { sheet == "setting:\($0.rawValue)" }
    }

    /// The group's sheet its page opens. Whoever opens it puts this back to nil.
    private(set) static var group = value("-sheet", in: ProcessInfo.processInfo.arguments).flatMap { groupSheet($0) }

    private static func groupSheet(_ words: String) -> PreviewGroupSheet? {
        do { return try PreviewFixture.launch?.groupSheet(words) } catch { PreviewFixture.refuse("\(error)") }
    }

    /// For a group's page: `group`'s sheet, by the press that opens it.
    struct OverGroup: ViewModifier {
        let model: AtGroupPageModel

        func body(content: Content) -> some View {
            content.task {
                guard PreviewSheet.group != nil else { return }
                // A sheet put up as the page slides in can be dropped.
                try? await Task.sleep(for: .seconds(1))
                for await isThere in Observations({ PreviewSheet.group.map(offers) ?? true }) where isThere { break }
                guard !Task.isCancelled, let sheet = PreviewSheet.group else { return }
                PreviewSheet.group = nil
                await open(sheet.kind)
            }
        }

        /// Never while the page's head loads: a sheet that names the group
        /// keeps the name it was opened with, which is the handle until then.
        private func offers(_ sheet: PreviewGroupSheet) -> Bool {
            guard model.did == sheet.did, model.head != .loading else { return false }
            switch sheet.kind {
            case .ask: return model.showsJoin && model.standing.press == .ask
            case .leave: return model.isIn
            case .delete: return model.canDelete
            default:
                guard case .rows(let rows) = model.run else { return false }
                return rows.contains { $0.id == row(sheet.kind) }
            }
        }

        private func open(_ kind: PreviewGroupSheet.Kind) async {
            switch kind {
            case .ask: await model.press()
            case .leave: model.openLeave()
            case .delete: model.openDelete()
            default: if let row = row(kind) { await model.open(row) }
            }
        }

        private func row(_ kind: PreviewGroupSheet.Kind) -> AtGroupPage.RunRow.ID? {
            switch kind {
            case .details: .details
            case .visibility: .visibility
            case .policy: .joinPolicy
            case .rules: .rules
            case .roles: .roles
            case .tracking: .tracking
            case .listing: .listing
            case .invite: .invite
            case .sent: .invitesOut
            case .delete, .leave, .ask: nil
            }
        }
    }

    private static func value(_ flag: String, in arguments: [String]) -> String? {
        arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    }

    private static func present(_ kind: String, _ detail: String?, in container: AppContainer) {
        let overlays = container.router.overlays
        let named = detail.map { $0.split(separator: "/", maxSplits: 1).map(String.init) } ?? []
        let tracker = container.store.trackers.first { $0.tracker.name == named.first } ?? container.store.trackers.first { $0.tracker.name == "Run" }
        switch kind {
        case "compose": container.compose.open(post(detail, tracker, container))
        case "log":
            let more = named.count > 1 ? named[1] : nil, edits = more == "edit"
            let entries = edits ? tracker.flatMap { container.store.entriesByTracker[$0.uri] } : nil
            let entry = entries?.max { ($0.entry.createdAt ?? "") < ($1.entry.createdAt ?? "") }
            overlays.openLogSheet(
                trackerUri: detail == nil ? nil : tracker?.uri, date: edits ? entry?.entry.date : more, rkey: entry?.rkey, edit: edits)
        case "add": overlays.openAddSheet()
        case "report":
            overlays.openReport(ReportTarget(type: "account", did: "did:plc:preview-mira", handle: "mira.bsky.social", name: "Mira"))
        case "import": if let tracker { overlays.openImportSheet(tracker.uri) }
        case "accounts": overlays.openAccounts(intent: detail == "add" ? .add : nil)
        case "library": if let tracker { Task { await library(tracker, named.count > 1 ? named[1] : nil, container) } }
        case "setting": break
        case "group":
            guard let sheet = group else { return }
            container.router.openGroup(sheet.handle)
            Task {
                try? await Task.sleep(for: .seconds(20))
                if group != nil { PreviewFixture.refuse("-sheet \(kind):\(detail ?? ""): this account isn't offered it there") }
            }
        default: PreviewFixture.refuse("-sheet \(kind): not one of the app's")
        }
    }

    private static func library(_ tracker: TrackerRef, _ title: String?, _ container: AppContainer) async {
        let overlays = container.router.overlays
        var uri: String?, film: FilmWork?
        if let title, let id = Library.libraryOf(tracker) {
            await container.libraries.load(id)
            let entry = container.libraries.entry(id), kept = id == .books ? Library.bookhiveBook : Library.Popfeed.log
            uri = entry.records(kept)?.first { $0.value["title"]?.stringValue == title }?.uri
            film = Library.filmWatchlist(
                items: entry.records(Library.Popfeed.listItem) ?? [], lists: entry.records(Library.Popfeed.list) ?? []
            ).first { $0.title == title }?.film
        }
        overlays.openLibrarySheet(tracker.uri, uri: uri, film: uri == nil ? film : nil)
    }

    private static func post(_ detail: String?, _ tracker: TrackerRef?, _ container: AppContainer) -> SharePayload {
        let link = "https://app.example.com/?ref=alexrivera.bsky.social"
        var post = SharePayload(
            kind: .log, message: "Run: 5.9 km today. 14.1 of 20 km this week.",
            embed: ExternalEmbed(uri: link, title: "Run", description: "14.1 of 20 km this week, tracked in the open by @alexrivera.bsky.social."),
            link: link, ogImageUrl: "https://app.example.com/api/og?kind=log&title=Run", subject: tracker?.uri)
        switch detail {
        case "first":
            post.trackerUri = tracker?.uri
            post.firstRun = true
        case "mentions":
            post.kind = .challenge
            post.message = "Autumn kilometres: 100 km by the end of November. In?"
            post.mentions = [
                Mention(did: "did:plc:preview-mira", handle: "mira.bsky.social"),
                Mention(did: "did:plc:preview-sam", handle: "sam-with-a-long-handle.example.com"),
                Mention(did: "did:plc:nobodyknowsthisaccount", handle: ""),
            ]
        case "long": post.message = String(repeating: "A long run along the canal, and back over the hill. ", count: 7)
        case "empty": post.message = ""
        case "private": post.subject = "at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/x"
        default: break
        }
        return post
    }

    private static func say(_ words: String, _ toasts: ToastCenter) {
        switch words {
        case "error": toasts.push("Couldn’t copy the link", .error, ttl: nil)
        case "three":
            toasts.push("Your sign-in has ended. Sign in again to save.", ttl: nil, action: ToastAction(label: "Sign in") {}, dismissible: false)
            toasts.push("Logged 42m of Reading", ttl: nil)
            toasts.push("Couldn’t copy the link", .error, ttl: nil)
        default: toasts.push(words, ttl: nil, action: ToastAction(label: "Undo") {})
        }
    }
}
#endif
