// A report being written (docs/ios/port/13-screens-social-you.md §3.2;
// `src/screens/moderation/ReportSheet.jsx`): why, the note, and what became of
// sending it. It goes to the app's server through `ReportService` and is never
// a record. What it says is `Moderation`'s.

import Foundation
import Observation

/// Reports begun and not sent, each kept while its sender signs in again. The
/// web keeps them for the tab; here they outlive the app being stopped behind
/// the sign-in, and go once the report is sent or closed, or the account
/// changes.
@MainActor public final class ReportDrafts {
    public struct Draft: Sendable, Hashable {
        public var reason: String
        public var details: String

        public init(reason: String, details: String) {
            self.reason = reason
            self.details = details
        }
    }

    nonisolated static let prefix = "report-draft:"
    private let kv: any KeyValueStore

    init(kv: any KeyValueStore) { self.kv = kv }

    /// By `Moderation.reportDraftKey`; `""` keeps nothing. A reason the app no
    /// longer offers reads as none, and the note is cut to its length.
    public subscript(key: String) -> Draft? {
        get {
            guard !key.isEmpty, let kept = kv.string(forKey: key).flatMap({ try? TrackerJSON.decode(Data($0.utf8)) })?.objectValue else { return nil }
            let reason = kept["reason"]?.stringValue ?? "", details = kept["details"]?.stringValue ?? ""
            return Draft(reason: ReportService.reasons.contains { $0.value == reason } ? reason : "",
                         details: JSText.utf16Prefix(details, ReportService.detailsMax))
        }
        set {
            guard !key.isEmpty else { return }
            kv.setString(newValue.map {
                OrderedJSON.object([.init("reason", .string($0.reason)), .init("details", .string($0.details))]).stringify()
            }, forKey: key)
        }
    }

    func removeAll() { kv.removeAll(withPrefix: Self.prefix) }
}

@MainActor @Observable public final class ReportFormModel {
    public enum Phase: Sendable, Hashable {
        case form, sent
        /// There is nowhere to send one: no backend, or one that keeps none.
        case unavailable
    }

    public let target: ReportTarget
    /// One of `ReportService.reasons`' values; "" until one is chosen.
    public var reason: String { didSet { asksReason = false } }
    public var details: String
    public private(set) var isSending = false
    /// Send was pressed with no reason chosen.
    public private(set) var asksReason = false
    private var isSent = false
    private var failure: ReportFailure?

    /// The token of the session that reports.
    public typealias SessionToken = @Sendable () async -> String?

    @ObservationIgnored private let service: ReportService
    @ObservationIgnored private let drafts: ReportDrafts
    @ObservationIgnored private let sync: SyncStatus
    @ObservationIgnored private let token: SessionToken
    private let key: String

    public init(_ target: ReportTarget, service: ReportService, drafts: ReportDrafts, sync: SyncStatus, token: @escaping SessionToken) {
        self.target = target
        self.service = service
        self.drafts = drafts
        self.sync = sync
        self.token = token
        key = Moderation.reportDraftKey(target)
        let kept = drafts[key]
        reason = kept?.reason ?? ""
        details = kept?.details ?? ""
    }

    public var phase: Phase {
        isSent ? .sent : !service.reportingEnabled || failure == .unavailable ? .unavailable : .form
    }

    /// What stands in the way, over the form. Offline now outranks what the
    /// last send ran into.
    public var problem: ReportFailure? { sync.online ? failure : .offline }
    /// The session is over: the sheet's button signs in rather than sends.
    public var needsSignIn: Bool { problem == .signedOut }

    /// It holds something a swipe would lose.
    public var isHolding: Bool { phase == .form && (!reason.isEmpty || !JSText.trim(details).isEmpty) }

    /// Sends it. Whether there was a reason to: without one, or offline, or
    /// while one is on its way, nothing is asked of the server.
    public func send() async {
        guard !isSending, sync.online, phase == .form else { return }
        guard !reason.isEmpty else {
            asksReason = true
            return
        }
        isSending = true
        failure = nil
        defer { isSending = false }
        do {
            _ = try await service.submitReport(token: await token(), subject: Moderation.reportSubject(target), reason: reason,
                                               details: JSText.trim(details))
            drafts[key] = nil
            isSent = true
        } catch {
            let answer = error as? XRPCError
            failure = Moderation.reportFailure(status: answer?.status, code: answer?.code, online: sync.online)
        }
    }

    /// Before the sign-in: what was chosen is kept for this same report.
    public func keep() { drafts[key] = ReportDrafts.Draft(reason: reason, details: details) }

    /// Back, signed in: it can be sent.
    public func signedInAgain() {
        if failure == .signedOut { failure = nil }
    }

    /// The sheet was closed: nothing of it is kept.
    public func discard() { drafts[key] = nil }
}
