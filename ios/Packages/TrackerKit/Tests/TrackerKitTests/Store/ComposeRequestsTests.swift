// ComposeRequests (docs/ios/port/02-store.md §1.17, §3.8, vectors §5.12;
// check-shell's "uiStore · the composer registry") and the payload it
// carries (06 §3.10).

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct ComposeRequestsTests {
    static func payload(_ n: Int) -> SharePayload {
        SharePayload(kind: .log, message: "\(n)", link: "", ogImageUrl: "")
    }

    @Test func registry() {
        let requests = ComposeRequests()
        for n in 0 ... 6 { requests.open(Self.payload(n)) }
        #expect(requests.pendingCount == 5 && ComposeRequests.maxQueued == 5)
        var got: [String] = []
        requests.setHandler { got.append($0.message) }
        #expect(got == ["2", "3", "4", "5", "6"], "in order, the newest kept")
        #expect(requests.pendingCount == 0)
        requests.open(Self.payload(9))
        #expect(got == ["2", "3", "4", "5", "6", "9"], "straight through")
        requests.setHandler(nil)
        requests.open(SharePayload(kind: .log, message: "", link: "", ogImageUrl: ""))
        #expect(requests.pendingCount == 1 && got.count == 6, "an empty payload queues too")
    }

    /// P9.1: an account change drops what waits and keeps the handler.
    @Test func clear() {
        let requests = ComposeRequests()
        requests.open(Self.payload(1))
        requests.clear()
        #expect(requests.pendingCount == 0)
        var got: [String] = []
        requests.setHandler { got.append($0.message) }
        requests.clear()
        requests.open(Self.payload(2))
        #expect(got == ["2"])
    }

    /// A handler that asks again while draining, or takes itself away.
    @Test func reentry() {
        let requests = ComposeRequests()
        for n in 0 ... 2 { requests.open(Self.payload(n)) }
        var got: [String] = []
        requests.setHandler { [weak requests] payload in
            got.append(payload.message)
            if payload.message == "0" { requests?.open(Self.payload(7)) }
            if payload.message == "1" { requests?.setHandler(nil) }
        }
        #expect(got == ["0", "7", "1"] && requests.pendingCount == 1)
    }

    @Test func embedJSON() throws {
        var embed = ExternalEmbed(uri: "https://a.test/s", title: "Run", description: "3 of 3")
        #expect(embed.json == ["$type": "app.bsky.embed.external",
                               "external": ["uri": "https://a.test/s", "title": "Run", "description": "3 of 3"]])
        let thumb: JSONObject = ["$type": "blob", "ref": ["$link": "bafy"], "mimeType": "image/png", "size": 12]
        embed.thumb = BlobRef(raw: thumb)
        #expect(embed.json["external"]?.objectValue?["thumb"] == .object(thumb))
        let data = try TrackerJSON.encoder.encode(embed)
        #expect(try TrackerJSON.decode(data) == .object(embed.json))
        #expect(try TrackerJSON.decoder.decode(ExternalEmbed.self, from: data) == embed)
        #expect(throws: DecodingError.self) {
            try TrackerJSON.decoder.decode(ExternalEmbed.self, from: Data(#"{"external":{"title":"x"}}"#.utf8))
        }
    }
}
