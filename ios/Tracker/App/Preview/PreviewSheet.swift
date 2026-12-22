// An app-wide sheet or a toast from the launch arguments, over whatever page
// the run opens on, so each can be looked at before the screen that opens it
// is built, and from a UI test:
//
//     -sheet compose            a tracker's post
//     -sheet compose:first      its first, offered as a preview
//     -sheet compose:mentions   a challenge's invite, to people found and not
//     -sheet compose:long       over the limit
//     -sheet log  log:Run  report  import:Running  accounts  accounts:add  library:Books
//     -toast "Mood: Good"       with Undo;  -toast error  ;  -toast three

#if DEBUG
import Foundation
import TrackerKit

@MainActor enum PreviewSheet {
    /// Opens what this launch asks for, once the account is in.
    static func open(in container: AppContainer, arguments: [String] = ProcessInfo.processInfo.arguments) async {
        let sheet = value("-sheet", in: arguments), toast = value("-toast", in: arguments)
        guard sheet != nil || toast != nil else { return }
        for await isReady in Observations({ container.router.phase == .ready && !container.store.trackers.isEmpty }) where isReady { break }
        if let sheet {
            let parts = sheet.split(separator: ":", maxSplits: 1).map(String.init)
            present(parts[0], parts.count > 1 ? parts[1] : nil, in: container)
        }
        if let toast { say(toast, container.toasts) }
    }

    private static func value(_ flag: String, in arguments: [String]) -> String? {
        arguments.firstIndex(of: flag).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
    }

    private static func present(_ kind: String, _ detail: String?, in container: AppContainer) {
        let overlays = container.router.overlays
        let tracker = container.store.trackers.first { $0.tracker.name == detail } ?? container.store.trackers.first { $0.tracker.name == "Run" }
        switch kind {
        case "compose": container.compose.open(post(detail, tracker, container))
        case "log": overlays.openLogSheet(trackerUri: detail == nil ? nil : tracker?.uri)
        case "report":
            overlays.openReport(ReportTarget(type: "account", did: "did:plc:preview-mira", handle: "mira.bsky.social", name: "Mira"))
        case "import": if let tracker { overlays.openImportSheet(tracker.uri) }
        case "accounts": overlays.openAccounts(intent: detail == "add" ? .add : nil)
        case "library": if let tracker { overlays.openLibrarySheet(tracker.uri) }
        default: fatalError("-sheet \(kind): not one of the app's")
        }
    }

    private static func post(_ detail: String?, _ tracker: TrackerRef?, _ container: AppContainer) -> SharePayload {
        let link = "https://app.example.com/s?kind=log&title=Run&to=%2F"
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
        case "private": post.subject = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/x"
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
