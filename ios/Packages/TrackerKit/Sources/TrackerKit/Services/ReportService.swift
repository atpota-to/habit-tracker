// services/reportService.js (03 §2.4.8, §2.8.13, §3.8): community-guideline
// reports.
//
// A report is private. Unlike every other thing this app keeps, it is not
// a record in the person's repo (world-readable, on the firehose): it is
// posted to the backend, which keeps it in a table only the app's
// moderators read (`backend/api/moderation/report.js`, `sql/021`). The
// person reported is never told, and the body names no reporter: the
// backend takes who reports from the session.
//
// The report sheet is the one caller. 06's `Moderation.reportSubject`
// builds what is reported and `Moderation.reportFailure` reads a failure's
// `status` and `code`; this file sends it.
//
// One difference from the JS, on purpose: a note cut at 1000 UTF-16 units
// inside a surrogate pair loses the half that is left (the JS sends it
// alone, escaped, which Postgres refuses, so the web's report fails to
// save). A Swift `String` cannot hold that half.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// One reason a report can give: the value the backend keeps, and the
/// sheet's words for it.
public struct ReportReason: Sendable, Equatable {
    public var value: String
    public var label: String
    /// The line under the label.
    public var help: String

    public init(value: String, label: String, help: String) {
        self.value = value
        self.label = label
        self.help = help
    }
}

public struct ReportService: Sendable {
    /// `REPORT_REASONS`, in the sheet's order. The values are plain words,
    /// not `com.atproto.moderation.defs#reason*`: a report goes to the
    /// app's own queue, not a Bluesky labeler. They are the backend's
    /// `REASONS`.
    public static let reasons: [ReportReason] = [
        ReportReason(value: "spam", label: "Spam", help: "Ads, scams or the same thing over and over"),
        ReportReason(value: "harassment", label: "Harassment", help: "Aimed at someone, or abusive"),
        ReportReason(value: "inappropriate", label: "Inappropriate", help: "Something that doesn’t belong here"),
        ReportReason(value: "misleading", label: "Misleading", help: "Pretending to be someone else, or false claims"),
        ReportReason(value: "other", label: "Something else", help: "Tell us what in the note, if you can"),
    ]

    /// `REPORT_DETAILS_MAX`: the note's length in UTF-16 units, the
    /// backend's `MAX_DETAILS`.
    public static let detailsMax = 1000

    /// `SUBJECT_LABEL`: the record word for a subject's type. A comment has
    /// none (the sheet's own words are `Moderation.reportTitle`).
    public static let subjectLabels: [String: String] = [
        "account": "account", "tracker": "tracker", "entry": "entry", "challenge": "challenge",
    ]

    /// `subjectLabel(type)`: `SUBJECT_LABEL[type] || 'content'`. Types are
    /// compared by code unit, as the JS compares keys. (A JS key of
    /// `Object.prototype`, such as `toString`, answers a function there;
    /// here it is "content".)
    public static func subjectLabel(_ type: String?) -> String {
        guard let type else { return "content" }
        return subjectLabels.first { JSText.utf8Equal($0.key, type) }?.value ?? "content"
    }

    /// The backend's route.
    static let path = "/moderation/report"

    private let config: AppConfig
    private let transport: any HTTPTransport

    public init(config: AppConfig, transport: any HTTPTransport) {
        self.config = config
        self.transport = transport
    }

    /// `reportingEnabled = !!BACKEND_URL`: there is a backend to post to.
    /// The backend can still answer that it has nowhere to keep reports
    /// (`not_configured`).
    public var reportingEnabled: Bool { config.backendBase != nil }

    /// reportService.js#submitReport: sends one report, and returns the
    /// `report` the backend answered (`{ id }`; `[:]` when it sent none, or
    /// one that is not an object, which the JS hands on and no caller
    /// reads).
    ///
    /// `POST <backend>/moderation/report` with `Authorization: Bearer
    /// <token>` and the JSON body `{ subjectType, reason, subjectUri,
    /// subjectDid, subjectCollection, details }`, written in that order as
    /// `JSON.stringify` writes it. `subjectType` is left out with no
    /// subject; an empty or missing `uri`, `did` or `collection` is `null`;
    /// `details` is `null` when empty, else its first `detailsMax` UTF-16
    /// units. The backend answers a duplicate within a day as a success.
    ///
    /// - Throws: `XRPCError`, as the JS's error carries `status` and
    ///   `code`, so `Moderation.reportFailure` can read it:
    ///   - no backend: `code` `not_configured`, no status, "Reporting is not
    ///     configured.", before anything is sent;
    ///   - no token (nil or ""): status 401, "You must be signed in to
    ///     report.", before anything is sent;
    ///   - no answer (offline, a timeout): no status and no code, worded as
    ///     the BFF client words it ("fetch failed");
    ///   - an answer that is not 2xx, or whose `success` is `false`: its
    ///     status, its `code` when it is text and not empty, and its
    ///     `error` when truthy (as `String(error)`), else "Report failed
    ///     (<status>)". A body that is not JSON reads as `{}`. A `code`
    ///     that is not text is left out: the JS keeps it as it is, and
    ///     `reportFailure`'s `===` never matches it, so the sheet reads it
    ///     as it reads none (a list's `String()` could spell
    ///     `not_configured`);
    ///   - a 2xx whose body is JSON's `null`: no status and no code, with
    ///     the words of the JS's TypeError (`data.report` of `null`).
    @discardableResult
    public func submitReport(token: String?, subject: ReportSubject?, reason: String, details: String = "") async throws -> JSONObject {
        guard config.backendBase != nil else {
            throw XRPCError(status: nil, code: "not_configured", message: "Reporting is not configured.")
        }
        guard let token, !token.isEmpty else {
            throw XRPCError(status: 401, code: nil, message: "You must be signed in to report.")
        }
        let response: HTTPResponse
        do {
            // A backend address that makes no URL is `fetch`'s TypeError.
            guard let url = config.backendEndpoint(Self.path) else { throw URLError(.badURL) }
            response = try await transport.send(HTTPRequest(
                method: .POST, url: url,
                headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"],
                body: Data(Self.body(subject: subject, reason: reason, details: details).utf8)))
        } catch {
            throw XRPCError(status: nil, code: nil, message: BFFClient.noAnswerWords(error))
        }
        // `res.json().catch(() => ({}))`
        let data = (try? TrackerJSON.decode(response.body)) ?? .object([:])
        let answer = data.objectValue
        guard response.ok, answer?["success"] != .bool(false) else {
            let error = answer?["error"]
            let code = answer?["code"]?.stringValue
            throw XRPCError(status: response.status, code: code?.isEmpty == false ? code : nil,
                            message: jsTruthy(error) ? jsString(error) : "Report failed (\(response.status))")
        }
        // `return data.report`, which throws for `null` alone.
        if data.isNull {
            throw XRPCError(status: nil, code: nil, message: "Cannot read properties of null (reading 'report')")
        }
        return answer?["report"]?.objectValue ?? [:]
    }

    /// The body `JSON.stringify` writes for the report, its keys in the JS's
    /// order.
    static func body(subject: ReportSubject?, reason: String, details: String) -> String {
        /// `x || null`.
        func orNull(_ text: String?) -> OrderedJSON {
            guard let text, !text.isEmpty else { return .null }
            return .string(text)
        }
        var members: [OrderedJSON.Member] = []
        if let subject { members.append(OrderedJSON.Member("subjectType", .string(subject.type.rawValue))) }
        members.append(OrderedJSON.Member("reason", .string(reason)))
        members.append(OrderedJSON.Member("subjectUri", orNull(subject?.uri)))
        members.append(OrderedJSON.Member("subjectDid", orNull(subject?.did)))
        members.append(OrderedJSON.Member("subjectCollection", orNull(subject?.collection)))
        members.append(OrderedJSON.Member("details", details.isEmpty ? .null : .string(clipped(details))))
        return OrderedJSON.object(members).stringify()
    }

    /// `String(details).slice(0, REPORT_DETAILS_MAX)`: the first 1000
    /// UTF-16 units. Where the cut falls inside a surrogate pair, the half
    /// before it is left out too (see the header).
    static func clipped(_ details: String) -> String {
        let units = Array(details.utf16)
        guard units.count > detailsMax else { return details }
        var kept = units[..<detailsMax]
        if let last = kept.last, UTF16.isLeadSurrogate(last) { kept = kept.dropLast() }
        return String(decoding: kept, as: UTF16.self)
    }
}
