// Accepting the terms (D-40) and what is said of the account's email (D-41):
// `Terms` and the email rows' words against `src/utils/terms.js`'s and
// `youSettings.js`'s own answers, written by
// `ios/Tools/export-trackerkit-data.mjs` into `terms.json` (check-terms), and
// the calls, the session and the gate over a scripted backend
// (`backend/scripts/check-account-terms.mjs` has the server's side).

import Foundation
import Testing
@testable import TrackerKit

private let x = "did:plc:x"

@Suite struct TermsTests {
    static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("terms.json")).objectValue) ?? [:]
    private static func rows(_ key: String) -> [JSONObject] { (fixture[key]?.arrayValue ?? []).compactMap(\.objectValue) }

    /// The app's copy of `constants/legal.js`: raised there, this fails until
    /// it is raised here.
    @Test func theVersionIsTheWebs() {
        #expect(Terms.version == Self.fixture["version"]?.intValue)
        #expect(Terms.policyDate == Self.fixture["policyDate"]?.stringValue)
    }

    @Test func whenTheyAreDue() {
        let rows = Self.rows("due")
        #expect(rows.count == 18)
        for row in rows {
            let accepted = row["accepted"]?.intValue, version = row["version"]?.intValue ?? 0
            #expect(Terms.isDue(accepted, version: version) == row["due"]?.boolValue, "\(row)")
            #expect(Terms.changed(accepted) == row["changed"]?.boolValue, "\(row)")
        }
        #expect(Terms.isDue(0) && !Terms.isDue(Terms.version) && !Terms.isDue(nil))
    }

    @Test func theStepsWords() {
        let pages = Self.rows("links").reduce(into: [String: String]()) { $0[$1["id"]?.stringValue ?? ""] = $1["label"]?.stringValue }
        #expect(pages == ["terms": LegalPage.terms.title, "privacy": LegalPage.privacy.title])
        let rows = Self.rows("words")
        #expect(rows.count == 16)
        for row in rows {
            let want = row["words"]?.objectValue ?? [:]
            let words = Terms.words(accepted: row["accepted"]?.intValue,
                                    contact: EmailContact(isOffered: row["email"] == .bool(true), isHeld: row["held"] == .bool(true)))
            #expect(words.title == want["title"]?.stringValue)
            let sentence = pages.reduce(want["read"]?.stringValue ?? "") { $0.replacing("{\($1.key)}", with: $1.value) }
            #expect(words.sentence == sentence)
            let linked = words.read.compactMap { part -> LegalPage? in if case .page(let page) = part { page } else { nil } }
            #expect(linked == [.terms, .privacy])
            #expect(words.publicRecords == want["publicRecords"]?.stringValue)
            #expect(words.email == want["email"]?.stringValue)
            #expect(words.news == want["news"]?.stringValue)
            #expect([words.agree, words.submit, words.saving] == ["agree", "submit", "saving"].map { want[$0]?.stringValue })
        }
        let failures = Self.fixture["failures"]?.objectValue ?? [:]
        for refusal in Terms.Refusal.allCases { #expect(refusal.words == failures[refusal.rawValue]?.stringValue) }
    }

    @Test func theEmailSheets() {
        func same(_ choices: [SettingChoice<Bool>], _ key: String) {
            let want = Self.rows(key)
            #expect(choices.map { $0.value ? "on" : "off" } == want.compactMap { $0["value"]?.stringValue })
            #expect(choices.map(\.title) == want.compactMap { $0["title"]?.stringValue })
            #expect(choices.map(\.description) == want.compactMap { $0["description"]?.stringValue })
        }
        same(YouSettings.emailNewsChoices(), "news")
        same(YouSettings.emailNotificationChoices(), "notifications")
        for row in Self.rows("sheet") { #expect(YouSettings.emailSheetWords(row["email"]?.stringValue) == row["words"]?.stringValue) }
    }

    // MARK: The gate

    /// After the deletion, before anything of the account is waited for, and
    /// never on what isn't known.
    @Test func whereTheGateAsks() {
        func phase(_ accepted: Int?, status: LoadStatus = .ready, ready: Bool = true, signedIn: Bool = true, replay: Bool = false,
                   deletion: GatePhase.Deletion = .init()) -> GatePhase {
            GatePhase.of(auth: .init(isReady: ready, isAuthenticated: signedIn, termsAccepted: accepted),
                         store: OnboardingFacts(load: LoadFacts(status: status, loadedAt: .now, settledAt: nil), onboardedAt: "x", hasTrackers: true,
                                                hasFolders: false),
                         sync: .init(online: true), onboardingOpen: replay, deletion: deletion)
        }
        for status in [LoadStatus.idle, .loading, .ready, .error] { #expect(phase(0, status: status) == .terms) }
        #expect(phase(0, replay: true) == .terms, "before first run")
        #expect(phase(nil) == .ready && phase(Terms.version) == .ready && phase(Terms.version + 1) == .ready)
        #expect(phase(0, ready: false) == .booting && phase(0, signedIn: false) == .signedOut)
        #expect(phase(0, deletion: .init(isUnderWay: true)) == .deleting && phase(0, deletion: .init(isStuck: true)) == .deleting)
        #expect(phase(0, deletion: .init(isDone: true)) == .deleted)
    }
}

@MainActor @Suite struct TermsSessionTests {
    /// `/oauth/session` from a server that keeps acceptances and addresses.
    static func session(_ did: String = x, accepted: JSONValue? = 0, keeps: Bool = true, held: Bool? = nil) -> JSONValue {
        var body = BFFRig.session(did).objectValue ?? [:]
        var can: JSONObject = ["spaces": true]
        if keeps { can["terms"] = true }
        if let accepted { body["terms"] = ["accepted": accepted] }
        if let held {
            can["email"] = true
            body["email"] = ["held": .bool(held)]
        }
        body["capabilities"] = .object(can)
        return .object(body)
    }

    private func stage(_ answers: MockTransport.Answer..., offline: Bool = false, kv: MemoryKeyValueStore = MemoryKeyValueStore()) -> (rig: BFFRig, auth: AuthSession) {
        let rig = BFFRig(tokens: [x: "tok"], active: x, offline: offline, kv: kv)
        for answer in answers { rig.net.enqueue(answer) }
        return (rig, AuthSession(client: rig.client, web: FakeWebAuthenticator(), kv: kv, coordinator: FakeCoordinator(), clock: rig.device))
    }

    @Test func whatTheLaunchWasTold() async {
        let rows: [(JSONValue, Int?, EmailContact)] = [
            (Self.session(), 0, .init()), (Self.session(accepted: 2, held: true), 2, .init(isOffered: true, isHeld: true)),
            (Self.session(held: false), 0, .init(isOffered: true)),
            // A server with nowhere to keep one, or that couldn't read it.
            (Self.session(keeps: false), nil, .init()), (Self.session(accepted: nil), nil, .init()), (Self.session(accepted: .null), nil, .init()),
            (Self.session(accepted: "1"), nil, .init()),
        ]
        for (answer, accepted, contact) in rows {
            let (_, auth) = stage(.json(answer))
            await auth.start()
            #expect(auth.isAuthenticated && auth.termsAccepted == accepted && auth.contact == contact, "\(answer)")
        }
    }

    /// Offline nobody is asked, and the check that follows doesn't bring it up
    /// over a page already drawn.
    @Test func aLaterCheckNeverAsks() async {
        let kv = MemoryKeyValueStore()
        let (rig, auth) = stage(offline: true, kv: kv)
        await auth.start()
        #expect(auth.offline && auth.termsAccepted == nil)
        rig.device.offline = false
        rig.net.enqueue(.json(Self.session(held: true)))
        await auth.revalidate()
        #expect(!auth.offline && auth.termsAccepted == nil && auth.contact == EmailContact(isOffered: true, isHeld: true))
        // Nothing of the address is on the device: the answer says only that there is one.
        #expect(!kv.keys.contains { kv.string(forKey: $0)?.contains("@") == true })
    }

    @Test func agreeing() async throws {
        let (rig, auth) = stage(.json(Self.session(held: true)))
        await auth.start()
        rig.net.enqueue(.json(["success": true, "accepted": .int(Terms.version), "news": true]))
        #expect(await auth.acceptTerms(news: true) == nil)
        #expect(auth.termsAccepted == Terms.version)
        let sent = try #require(rig.net.requests.last)
        #expect(sent.url.absoluteString == "https://bff.test/account/terms" && sent.method == .POST && sent.timeout == 20 && sent.bearer == "tok")
        #expect(sent.bodyText == #"{"version":\#(Terms.version),"policyDate":"\#(Terms.policyDate)","client":"ios","news":true}"#)
        // With no tick it says nothing of the newsletter: agreeing turns nothing off.
        rig.net.enqueue(.json(["success": true, "accepted": 4]))
        #expect(await auth.acceptTerms() == nil && auth.termsAccepted == 4)
        #expect(rig.net.requests.last?.bodyText == #"{"version":\#(Terms.version),"policyDate":"\#(Terms.policyDate)","client":"ios"}"#)
        // A later check says what it likes of them.
        rig.net.enqueue(.json(Self.session(accepted: 0)))
        await auth.revalidate()
        #expect(auth.termsAccepted == 4)
    }

    /// Not kept: it says why, and the gate still asks.
    @Test func anAgreementThatIsntKept() async {
        let rows: [(MockTransport.Answer, Terms.Refusal)] = [
            (.json(["success": false, "code": "not_configured"], status: 503), .failed), (.json(["success": false, "code": "BAD_REQUEST"], status: 400), .failed),
            (.text("<html>", status: 502), .failed), (.text("<html>", status: 404), .offline), (.json([:]), .offline),
            (.json(["success": false]), .offline), (.failure(URLError(.notConnectedToInternet)), .offline), (.failure(URLError(.timedOut)), .offline),
        ]
        for (answer, refusal) in rows {
            let (rig, auth) = stage(.json(Self.session()))
            await auth.start()
            rig.net.enqueue(answer)
            #expect(await auth.acceptTerms() == refusal)
            #expect(auth.termsAccepted == 0)
        }
    }

    /// Nothing is sent for an account whose deletion has begun.
    @Test func notWhileItIsDeleted() async {
        let (rig, auth) = stage(.json(Self.session(held: true)))
        await auth.start()
        let email = EmailChoicesModel(auth: auth), before = rig.net.requests.count
        #expect(auth.marks.begin(x, DeletionFlag()))
        #expect(await auth.acceptTerms() == .failed)
        await email.read()
        #expect(await email.set(.news, true) && email.choices == nil)
        #expect(rig.net.requests.count == before)
    }

    // MARK: The two email choices

    private static func choices(_ email: JSONValue = "me@example.test", news: Bool = false, notifications: Bool = false) -> JSONValue {
        ["success": true, "email": email, "confirmed": true, "news": .bool(news), "notifications": .bool(notifications)]
    }

    @Test func theChoices() async throws {
        let (rig, auth) = stage(.json(Self.session(held: true)))
        await auth.start()
        let model = EmailChoicesModel(auth: auth)
        #expect(model.choices == nil)
        // A read that fails says nothing.
        rig.net.enqueue(.json(["success": false, "error": "UNAVAILABLE"], status: 503))
        await model.read()
        #expect(model.choices == nil)
        rig.net.enqueue(.json(Self.choices()))
        await model.read()
        #expect(model.choices == EmailChoices(email: "me@example.test", confirmed: true))
        #expect(rig.net.requests.last?.method == .GET && rig.net.requests.last?.path == "/account/email" && rig.net.requests.last?.bearer == "tok")
        // One at a time, as the server then has them.
        rig.net.enqueue(.json(Self.choices(news: true)))
        #expect(await model.set(.news, true) && model.choices?.news == true && model.choices?.notifications == false)
        #expect(rig.net.requests.last?.bodyText == #"{"news":true}"# && rig.net.requests.last?.method == .POST)
        // The same again sends nothing.
        let sent = rig.net.requests.count
        #expect(await model.set(.news, true) && rig.net.requests.count == sent)
        // Not kept: put back, and said.
        rig.net.enqueue(.json(["success": false, "error": "NO_EMAIL"], status: 409))
        #expect(await !model.set(.notifications, true) && model.choices == EmailChoices(email: "me@example.test", confirmed: true, news: true))
        // No address kept: the rows go.
        rig.net.enqueue(.json(Self.choices(.null)))
        await model.read()
        #expect(model.choices == EmailChoices(confirmed: true))
        #expect(!rig.kvKeys.contains { rig.kv.string(forKey: $0)?.contains("example.test") == true })
    }
}
