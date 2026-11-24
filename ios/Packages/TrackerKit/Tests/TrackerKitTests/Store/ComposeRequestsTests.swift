import Testing
import TrackerKit

/// The composer's registry (02 §2.24): 02 §5.12's vectors (check-shell
/// "uiStore · the composer registry") and every step of
/// `js-store-device-compose.json`, which ran state/uiStore.js itself.
@Suite struct ComposeRequestsTests {
    /// A payload standing for the JS's `{ n }`: its `message` is the number,
    /// and `""` is the empty payload `{}`.
    private static func payload(_ n: Int?) -> SharePayload {
        SharePayload(kind: .log, message: n.map(String.init) ?? "", link: "", ogImageUrl: "")
    }

    private static func number(_ payload: SharePayload) -> Int? {
        Int(payload.message)
    }

    @MainActor private final class Got {
        var all: [Int?] = []
    }

    @MainActor @Test func theRegistryQueuesDrainsAndHandsOver() {
        let compose = ComposeRequests()
        #expect(ComposeRequests.maxQueued == 5)
        compose.setHandler(nil)
        for n in 0...6 { compose.open(Self.payload(n)) }
        #expect(compose.pendingCount == 5)                                         // queued, capped at five
        let got = Got()
        compose.setHandler { got.all.append(Self.number($0)) }
        #expect(got.all == [2, 3, 4, 5, 6])                                        // drained in order, the newest kept
        #expect(compose.pendingCount == 0)
        compose.open(Self.payload(9))
        #expect(got.all == [2, 3, 4, 5, 6, 9])                                     // straight through
        compose.setHandler(nil)
        compose.open(Self.payload(nil))
        #expect(compose.pendingCount == 1)                                         // an empty payload queues too
    }

    /// A payload is handed over as it was opened.
    @MainActor @Test func aPayloadArrivesWhole() {
        let compose = ComposeRequests()
        let sent = SharePayload(kind: .challenge, message: "Join me", mentions: [Mention(did: "did:plc:sam", handle: "sam.test")],
                                link: "https://example.test/s?x=1", ogImageUrl: "https://example.test/api/og?x=1",
                                subject: "at://did:plc:me/to.atpota.tracker.challenge/c1", visibility: "public")
        compose.open(sent)
        var received: [SharePayload] = []
        compose.setHandler { received.append($0) }
        #expect(received == [sent])
        #expect(ShareKind.allRawValues == ["log", "challenge", "invite"])
    }

    /// A tracker's first auto-share (trackerStore.js#maybeAutoShare, 02
    /// §5.15): `{ kind: 'log', trackerUri, firstRun: true, message, embed,
    /// link, ogImageUrl }`, the flag the composer's preview reads, arrives
    /// with it.
    @MainActor @Test func aFirstAutoShareArrivesWithItsFlag() {
        let compose = ComposeRequests()
        let first = SharePayload(kind: .log, message: "Logged Run", link: "https://example.test/s?x=1",
                                 ogImageUrl: "https://example.test/api/og?x=1",
                                 trackerUri: "at://did:plc:me/to.atpota.tracker.number/run", firstRun: true)
        #expect(SharePayload(kind: .log, message: "", link: "", ogImageUrl: "").firstRun == nil)   // previewTrackerShare: no `firstRun`
        compose.open(first)
        var received: [SharePayload] = []
        compose.setHandler { received.append($0) }
        #expect(received == [first])
        #expect(received.first?.firstRun == true)
        #expect(received.first?.trackerUri == "at://did:plc:me/to.atpota.tracker.number/run")
        var other = first
        other.firstRun = nil
        #expect(other != first)                                                    // the flag is part of the payload
    }

    @MainActor @Test func everyStepMatchesTheJS() throws {
        let f: JSStoreDeviceFixture.Compose = try JSStoreDeviceFixture.load("js-store-device-compose")
        #expect(f.maxQueued == ComposeRequests.maxQueued)
        var steps = 0
        for sequence in f.sequences {
            let compose = ComposeRequests()
            let got = Got()
            func record(_ p: SharePayload) {
                got.all.append(Self.number(p))
            }
            // `echo` opens n + 100 from inside itself for an n that leaves 1 by 4, below 100.
            func echo(_ p: SharePayload) {
                record(p)
                if let n = Self.number(p), n < 100, n % 4 == 1 { compose.open(Self.payload(n + 100)) }
            }
            for (index, step) in sequence.steps.enumerated() {
                switch (step.do, step.kind) {
                case ("open", _): compose.open(Self.payload(step.n))
                case ("handler", "record"?): compose.setHandler(record)
                case ("handler", "echo"?): compose.setHandler(echo)
                case ("handler", "none"?): compose.setHandler(nil)
                default: Issue.record("\(sequence.name), step \(index): no such step")
                }
                #expect(got.all == step.got, "\(sequence.name), step \(index): what the handlers had")
                #expect(compose.pendingCount == step.pending, "\(sequence.name), step \(index): pending")
                steps += 1
            }
        }
        #expect(steps > 300)
    }
}

private extension ShareKind {
    static var allRawValues: [String] {
        [ShareKind.log, .challenge, .invite].map(\.rawValue)
    }
}
