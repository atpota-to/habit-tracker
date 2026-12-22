// Services/ReportService.swift (owner 03; docs/ios/port/03-services.md
// §2.8.13, §3.8; `src/services/reportService.js`): a report to the app's
// moderators. The one thing the app writes that is never a record: a record
// is public, so a report goes to the backend, which keeps it where only the
// moderators read it, and nobody is told who sent it. Who reports is the
// session's account; the body names no reporter.

import Foundation

/// Why something is reported, with its words.
public struct ReportReason: Sendable, Equatable {
    public var value: String
    public var label: String
    public var help: String

    public init(value: String, label: String, help: String) {
        self.value = value
        self.label = label
        self.help = help
    }
}

public struct ReportService: Sendable {
    /// `REPORT_REASONS`, in the sheet's order; the backend takes these values only.
    public static let reasons = [
        ReportReason(value: "spam", label: "Spam", help: "Ads, scams or the same thing over and over"),
        ReportReason(value: "harassment", label: "Harassment", help: "Aimed at someone, or abusive"),
        ReportReason(value: "inappropriate", label: "Inappropriate", help: "Something that doesn’t belong here"),
        ReportReason(value: "misleading", label: "Misleading", help: "Pretending to be someone else, or false claims"),
        ReportReason(value: "other", label: "Something else", help: "Tell us what in the note, if you can"),
    ]

    /// The longest note, in UTF-16 units; a longer one is cut.
    public static let detailsMax = 1000

    /// `SUBJECT_LABEL`.
    public static let subjectLabels = [
        "account": "account", "tracker": "tracker", "entry": "entry", "challenge": "challenge",
    ]

    /// The record word for what is reported; "content" for any other. The
    /// sheet's own titles are `Moderation.reportTitle`'s.
    public static func subjectLabel(_ type: String?) -> String {
        type.flatMap { subjectLabels[$0] } ?? "content"
    }

    private let config: AppConfig
    private let transport: any HTTPTransport

    public init(config: AppConfig, transport: any HTTPTransport) {
        self.config = config
        self.transport = transport
    }

    /// Whether there is a backend to send one to. It may still have nowhere to
    /// keep reports: `submitReport` then throws `not_configured`.
    public var reportingEnabled: Bool { config.backendURL != nil }

    /// Sends one, and gives what the backend kept (`{ id }`). Throws an
    /// `XRPCError` that `Moderation.reportFailure` reads: `code`
    /// `not_configured` when there is nowhere to keep it, 401 when the session
    /// lapsed, 429 `rate_limited` past 20 in an hour; or the transport's own
    /// error when nothing answered.
    public func submitReport(token: String?, subject: ReportSubject?, reason: String,
                             details: String = "") async throws -> JSONObject {
        guard let backend = config.backendURL else {
            throw XRPCError(status: nil, code: "not_configured", message: "Reporting is not configured.")
        }
        guard let token, !token.isEmpty else {
            throw XRPCError(status: 401, code: nil, message: "You must be signed in to report.")
        }
        guard let url = URL(string: backend.absoluteString + "/moderation/report") else { throw URLError(.badURL) }

        func text(_ value: String?) -> OrderedJSON { value.flatMap { $0.isEmpty ? nil : .string($0) } ?? .null }
        let note = String(decoding: details.utf16.prefix(Self.detailsMax), as: UTF16.self)
        var body = [
            OrderedJSON.Member("reason", .string(reason)),
            .init("subjectUri", text(subject?.uri)),
            .init("subjectDid", text(subject?.did)),
            .init("subjectCollection", text(subject?.collection)),
            .init("details", text(note)),
        ]
        if let subject { body.insert(.init("subjectType", .string(subject.type.rawValue)), at: 0) }

        let response = try await transport.send(HTTPRequest(
            method: .POST, url: url,
            headers: ["Authorization": "Bearer \(token)", "Content-Type": "application/json"],
            body: Data(OrderedJSON.object(body).stringify().utf8)))
        let data = (try? response.json())?.objectValue
        guard response.ok, let data, data["success"] != .bool(false) else {
            // A page with a good status (a hotel's sign-in) is no answer: the
            // web takes one for a report sent.
            throw XRPCError(status: response.ok && data == nil ? nil : response.status, code: SocialRows.text(data, "code"),
                            message: SocialRows.text(data, "error") ?? "Report failed (\(response.status))")
        }
        return data["report"]?.objectValue ?? [:]
    }
}
