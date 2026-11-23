import Foundation
import Synchronization
import Testing
import TrackerKit

/// `BFFClient` against the web's own client, step by step
/// (`js-bff-client.json`, written by `ios/Tools/trackerkit-data/bff.mjs`
/// from oauth-client-backend.js#BackendOAuthClient run over a fake
/// window, storage and fetch). Each scenario is one browser, whose client
/// the web makes again at each page load (a sign-in's return, the reload
/// after a sign-out), and one Swift client, which starts afresh at those
/// two calls: it is given the same saved state and the same answers, makes
/// the same calls, and must send the same requests, answer the same, end
/// in the same state with the same things saved, and report the same
/// statuses.
extension BFFClientTests {
    struct ClientFixture: Decodable {
        var backend: String
        var timeout: Double
        var scenarios: [Scenario]
        var logins: [Login]

        struct Login: Decodable {
            var handle: String
            var callback: String
            var url: String
        }

        struct Scenario: Decodable {
            var name: String
            var backend: Bool?
            var online: Bool?
            var storage: [String: String]
            var steps: [Step]
        }

        struct Step: Decodable {
            var `do`: String
            var query: String?
            var method: String?
            var nsid: String?
            var params: [[JSONValue]]?
            var body: JSONValue?
            var atprotoProxy: String?
            var space: String?
            var collections: [String]?
            var dids: [String]?
            var bytes: [UInt8]?
            var encoding: String?
            var online: Bool?
            var answers: [Answer]?
            var requests: [Request]?
            var background: Bool?
            var result: Outcome?
            var emitted: [Status]?
            var state: State?
            var storage: Storage?
        }

        struct Answer: Decodable {
            var status: Int?
            var body: String?
            var `throws`: Bool?
        }

        struct Request: Decodable {
            var method: String
            var url: String
            var headers: [String: String]
            var body: String?
            var timeout: Double?
        }

        struct Session: Decodable {
            var did: String
            /// Absent only for a session the web took whole from a profile
            /// cache that had none; the port reads that one's `sub` as the
            /// DID (`BFFSessionInfo`).
            var sub: String?
            var handle: String?
            var displayName: String?
            var avatar: String?

            var info: BFFSessionInfo {
                BFFSessionInfo(did: did, sub: sub, handle: handle, displayName: displayName, avatar: avatar)
            }
        }

        /// A key is absent where the JS has null, undefined or false.
        struct Status: Decodable {
            var offline: Bool?
            var needsSignIn: Bool?
            var reason: String?
            var session: Session?

            var status: AuthStatus {
                AuthStatus(offline: offline ?? false, needsSignIn: needsSignIn ?? false,
                           signInReason: reason.flatMap(SignInReason.init(rawValue:)), session: session?.info)
            }
        }

        struct State: Decodable {
            var token: String?
            var did: String?
            var session: Session?
            var spaces: Bool?
            var authError: String?
            var offline: Bool?
            var needsSignIn: Bool?
            var reason: String?
        }

        struct Storage: Decodable {
            var active: String?
            var tokens: [String: String]
            var profiles: [String: String]
        }

        /// What a call answered: `initialize`'s keys, a status's keys, or
        /// `ok` with a `value`, or `threw`.
        struct Outcome: Decodable {
            var authenticated: Bool?
            var session: Session?
            var offline: Bool?
            var needsSignIn: Bool?
            var reason: String?
            var ok: Bool?
            var value: JSONValue?
            var threw: Threw?

            struct Threw: Decodable {
                var network: Bool?
                var message: String?
                var code: String?
                var status: Int?
            }

            var status: AuthStatus {
                Status(offline: offline, needsSignIn: needsSignIn, reason: reason, session: session).status
            }
        }

        /// The folder a larger run of the same exporter was written to,
        /// when the environment names one (`bff.mjs#build`).
        static let override = ProcessInfo.processInfo.environment["TRACKERKIT_BFF_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

        static func load() throws -> ClientFixture {
            guard let override else { return try JSCoreFixture.load("js-bff-client") }
            let url = URL(fileURLWithPath: override).appendingPathComponent("js-bff-client.json")
            return try JSONDecoder().decode(ClientFixture.self, from: Data(contentsOf: url))
        }
    }

    /// localStorage's three kinds of key, as the web's client keeps them:
    /// the fixture seeds a token with no pointer, a pointer with no token
    /// and an empty one of each, which `InMemorySessionTokenStore` cannot
    /// be made to hold.
    final class SeededTokenStore: SessionTokenStore {
        struct Held: Sendable {
            var tokens: [String: String] = [:]
            var active: String?
        }

        private let held: Mutex<Held>

        init(tokens: [String: String], active: String?) {
            held = Mutex(Held(tokens: tokens, active: active))
        }

        var snapshot: Held { held.withLock { $0 } }

        func token(for did: String) -> String? { held.withLock { $0.tokens[did] } }
        func activeDid() -> String? { held.withLock { $0.active } }

        func setToken(_ token: String, for did: String) {
            held.withLock { state in
                state.tokens[did] = token
                state.active = did
            }
        }

        func clearToken(for did: String?) {
            held.withLock { state in
                if let did, !did.isEmpty { state.tokens[did] = nil }
                state.active = nil
            }
        }
    }

    private static let sessionPrefix = "tracker-backend-session-"
    private static let profilePrefix = "tracker-backend-profile-"
    private static let pointerKey = "tracker-backend-did"

    /// A profile cache as its reader takes it: the session's five keys
    /// and whether `capabilities.spaces` is the boolean true. nil for a
    /// text that is no JSON object, which is then compared as text.
    private func cachedProfile(_ text: String) -> JSONValue? {
        guard let object = (try? TrackerJSON.decode(Data(text.utf8)))?.objectValue else { return nil }
        var session: JSONObject = [:]
        for key in ["did", "sub", "handle", "displayName", "avatar"] {
            if let value = object["session"]?.objectValue?[key]?.stringValue { session[key] = .string(value) }
        }
        return ["hasSession": .bool(object["session"]?.objectValue != nil), "session": .object(session),
                "spaces": .bool(object["capabilities"]?.objectValue?["spaces"] == .bool(true))]
    }

    private func queryItems(_ pairs: [[JSONValue]]) -> QueryItems {
        pairs.compactMap { pair -> (String, QueryValue?)? in
            guard pair.count == 2, let name = pair[0].stringValue else { return nil }
            switch pair[1] {
            case .string(let text): return (name, .string(text))
            case .int(let number): return (name, .int(number))
            case .bool(let flag): return (name, .bool(flag))
            case .array(let items): return (name, .list(items.compactMap(\.stringValue)))
            default: return (name, nil)
            }
        }
    }

    @Test(.timeLimit(.minutes(10))) func theClientDoesWhatTheWebsClientDoes() async throws {
        let fixture = try ClientFixture.load()
        #expect(fixture.timeout == 8)
        let callback = try #require(URL(string: "tracker://oauth/callback"))
        var rows = Mismatches()
        var steps = 0

        for scenario in fixture.scenarios {
            // The browser's storage, as the port keeps it.
            var seededTokens: [String: String] = [:]
            let kv = MemoryKeyValueStore()
            var dids = Set<String>()
            for (key, value) in scenario.storage {
                if key.hasPrefix(Self.sessionPrefix) {
                    seededTokens[String(key.dropFirst(Self.sessionPrefix.count))] = value
                } else if key.hasPrefix(Self.profilePrefix) {
                    kv.setString(value, forKey: key)
                    dids.insert(String(key.dropFirst(Self.profilePrefix.count)))
                }
            }
            for step in scenario.steps { dids.formUnion((step.storage?.profiles ?? [:]).keys) }
            let tokens = SeededTokenStore(tokens: seededTokens, active: scenario.storage[Self.pointerKey])
            let transport = MockTransport()
            let knownOffline = Flag(!(scenario.online ?? true))
            let config = AppConfig(backendURL: scenario.backend == false ? nil : URL(string: fixture.backend), supabaseURL: nil,
                                   supabaseAnonKey: nil, webAppURL: nil, oauthCallbackURL: callback)
            var client: BFFClient? = BFFClient(config: config, transport: transport, tokens: tokens, kv: kv,
                                               isKnownOffline: { knownOffline.isOn })
            let statuses = try #require(client).statusUpdates
            var emitted: [AuthStatus] = []
            var state = ClientFixture.State()
            var storage = ClientFixture.Storage(active: scenario.storage[Self.pointerKey], tokens: seededTokens, profiles: [:])
            var profiles: [String: String] = [:]
            for did in dids { profiles[did] = scenario.storage[Self.profilePrefix + did] }
            storage.profiles = profiles

            for (index, step) in scenario.steps.enumerated() {
                steps += 1
                let at = "\(scenario.name), step \(index + 1) (\(step.do))"
                let live = try #require(client)
                transport.clearRequests()
                let answers = step.answers ?? []
                let gate = MockGate()
                for (place, answer) in answers.enumerated() {
                    // The check a proxy call starts and does not wait for is
                    // held until the call has answered.
                    let held = step.background == true && place == answers.count - 1 ? gate : nil
                    if answer.throws == true {
                        transport.enqueue(throwing: URLError(.notConnectedToInternet), after: held)
                    } else {
                        transport.enqueue(HTTPResponse(status: answer.status ?? 0, body: Data((answer.body ?? "").utf8)), after: held)
                    }
                }

                let result = step.result
                switch step.do {
                case "initialize", "callback":
                    let got: InitializeResult
                    if step.do == "callback" {
                        let query = step.query ?? ""
                        let url = try #require(URL(string: callback.absoluteString + (query.isEmpty ? "" : "?" + query)), "\(at): no URL")
                        got = await live.completeSignIn(callbackURL: url)
                    } else {
                        got = await live.initialize()
                    }
                    let authenticated = result?.authenticated ?? false
                    rows.check(got.authenticated, authenticated, "\(at) authenticated")
                    rows.check(got.session, result?.session?.info, "\(at) session")
                    rows.check(got.offline, authenticated ? (result?.offline ?? false) : nil, "\(at) offline")
                case "revalidate":
                    rows.check(await live.revalidate(), result?.status, "\(at) status")
                case "revalidateTwice":
                    // Both in one turn of the actor, as the JS makes both in one tick.
                    let both = await live.revalidateTwice()
                    rows.check(await both[0].value, result?.status, "\(at) first status")
                    rows.check(await both[1].value, result?.status, "\(at) second status")
                case "proxy", "readSpace", "upload":
                    var value: JSONValue?
                    var read: SpaceReadResult?
                    var thrown: XRPCError?
                    do {
                        if step.do == "proxy" {
                            let method = try #require(HTTPMethod(rawValue: step.method ?? ""), "\(at): no method")
                            value = try await live.proxyCall(method, step.nsid ?? "", params: queryItems(step.params ?? []),
                                                             body: step.body?.objectValue, atprotoProxy: step.atprotoProxy)
                        } else if step.do == "readSpace" {
                            read = try await live.readSpace(space: step.space ?? "", collections: step.collections ?? [], dids: step.dids)
                        } else {
                            value = try await live.uploadBlob(Data(step.bytes ?? []), encoding: step.encoding)
                        }
                    } catch let error as XRPCError {
                        thrown = error
                    }
                    if let threw = result?.threw {
                        rows.check(thrown != nil, true, "\(at) threw")
                        rows.check(thrown?.status, threw.status, "\(at) error status")
                        rows.checkText(thrown?.code, threw.code, "\(at) error code")
                        // A request with no answer has Node's words on both sides.
                        rows.checkText(thrown?.message, threw.message, "\(at) error message")
                    } else {
                        rows.check(thrown, nil, "\(at) threw")
                        if step.do == "readSpace" {
                            let data = result?.value ?? .null
                            let want = data == .null ? SpaceReadResult()
                                : try TrackerJSON.decoder.decode(SpaceReadResult.self, from: TrackerJSON.encode(data))
                            rows.check(read, want, "\(at) answer")
                        } else {
                            rows.check(value, result?.value ?? .null, "\(at) answer")
                        }
                    }
                case "signOut":
                    await live.signOut()
                case "net":
                    knownOffline.set(!(step.online ?? true))
                default:
                    Issue.record("\(at): no step called \(step.do)")
                }

                let asked = step.requests ?? []
                if step.background == true {
                    // The check must have been started by the call itself.
                    await transport.waitForRequests(asked.count, within: 60)
                    // If it has ended by the time it is joined, the join is a
                    // second check: that one gets no answer and changes nothing.
                    transport.setHandler { _ in throw URLError(.timedOut) }
                    gate.open()
                    _ = await live.revalidate()
                    transport.setHandler(nil)
                }

                // The requests.
                let sent = transport.requests
                rows.check(step.background == true ? sent.count >= asked.count : sent.count == asked.count, true,
                           "\(at) made \(sent.count) requests, the JS \(asked.count)")
                for (request, want) in zip(sent, asked) {
                    rows.check(request.method.rawValue, want.method, "\(at) method")
                    rows.checkText(request.url.absoluteString, want.url, "\(at) url")
                    rows.check(request.headers, want.headers, "\(at) headers")
                    rows.check(request.timeout, want.timeout, "\(at) timeout")
                    // JSON.stringify and the package's writer order keys differently.
                    rows.check(request.bodyJSON, want.body.flatMap { try? TrackerJSON.decode(Data($0.utf8)) }, "\(at) body")
                    rows.check(request.body == nil, want.body == nil, "\(at) has a body")
                }
                rows.check(transport.unused, 0, "\(at) answers left over")

                // The client.
                if let next = step.state { state = next }
                let now = await live.state()
                rows.checkText(now.token, state.token, "\(at) token")
                rows.checkText(now.did, state.did, "\(at) did")
                rows.check(now.session, state.session?.info, "\(at) held session")
                rows.check(now.spaces, state.spaces ?? false, "\(at) spaces")
                rows.checkText(now.authError, state.authError, "\(at) authError")
                rows.check(now.offline, state.offline ?? false, "\(at) offline flag")
                rows.check(now.needsSignIn, state.needsSignIn ?? false, "\(at) needsSignIn")
                rows.check(now.reason?.rawValue, state.reason, "\(at) reason")
                rows.check(await live.status(),
                           AuthStatus(offline: state.offline ?? false, needsSignIn: state.needsSignIn ?? false,
                                      signInReason: state.reason.flatMap(SignInReason.init(rawValue:)), session: state.session?.info),
                           "\(at) status()")

                // What is saved.
                if let next = step.storage { storage = next }
                let saved = tokens.snapshot
                rows.checkText(saved.active, storage.active, "\(at) pointer")
                rows.check(saved.tokens, storage.tokens, "\(at) tokens")
                for did in dids.sorted() {
                    let mine = kv.string(forKey: Self.profilePrefix + did)
                    let theirs = storage.profiles[did]
                    if let mine, let theirs, let a = cachedProfile(mine), let b = cachedProfile(theirs) {
                        rows.check(a, b, "\(at) profile of \(did)")
                    } else {
                        rows.checkText(mine, theirs, "\(at) profile text of \(did)")
                    }
                }
                emitted += (step.emitted ?? []).map(\.status)
            }

            // Every status the client reported, in order. The stream ends
            // when the client is gone.
            client = nil
            var reported: [AuthStatus] = []
            for await status in statuses { reported.append(status) }
            rows.check(reported, emitted, "\(scenario.name): statuses")
        }
        rows.report("BFFClient")
        #expect(fixture.scenarios.count >= 150 && steps >= 500)
    }

    /// `${backend}/oauth/login` with `handle` and `redirect_uri` set the
    /// way the web's signIn() sets them.
    @Test func theLoginAddressIsWrittenAsTheWebWritesIt() async throws {
        let fixture = try ClientFixture.load()
        var rows = Mismatches()
        for login in fixture.logins {
            let config = AppConfig(backendURL: URL(string: fixture.backend), supabaseURL: nil, supabaseAnonKey: nil, webAppURL: nil,
                                   oauthCallbackURL: try #require(URL(string: login.callback)))
            let client = BFFClient(config: config, transport: MockTransport(), tokens: InMemorySessionTokenStore(), kv: MemoryKeyValueStore(),
                                   isKnownOffline: { false })
            rows.checkText(try await client.loginURL(handle: login.handle).absoluteString, login.url, "loginURL(\(String(reflecting: login.handle)))")
        }
        rows.report("BFFClient.loginURL")
        #expect(fixture.logins.count >= 10)
    }
}
