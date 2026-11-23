import Foundation
import Testing
import TrackerKit

/// check-shell's `auth` group, check-welcome's `auth words` and 11 §11's
/// vectors, then every row of `js-shell-auth.json`. `PDSHosts` is checked
/// here too (11 §11.2).
@Suite struct AuthWordsTests {
    private typealias Words = AuthWords.SignInWords

    // MARK: check-shell and check-welcome

    @Test func signInErrorWords() {
        #expect(AuthWords.signInErrorWords("access_denied") == Words.cancelled)
        // A host's description of a refusal.
        #expect(AuthWords.signInErrorWords("The user rejected the request") == Words.cancelled)
        // The backend's own sentence.
        #expect(AuthWords.signInErrorWords("This sign-in link has expired or was already used. Please sign in again.") == Words.expired)
        #expect(AuthWords.signInErrorWords("temporarily_unavailable") == Words.unavailable)
        #expect(AuthWords.signInErrorWords("VITE_BACKEND_URL is not set.") == Words.notSetUp)
        // Anything else is generic: no code is shown as it is.
        #expect(AuthWords.signInErrorWords("server_error") == Words.generic)
        #expect(AuthWords.signInErrorWords("invalid_request") == Words.generic)
        // None.
        #expect(AuthWords.signInErrorWords(nil) == "")
        #expect(AuthWords.signInErrorWords("") == "")
        #expect(AuthWords.signInErrorWords("  ") == "")
        // 11 §11.1.
        #expect(AuthWords.signInErrorWords("invalid_grant") == Words.expired)
        #expect(AuthWords.signInErrorWords("fetch failed") == Words.unavailable)
        #expect(AuthWords.signInErrorWords("boom") == Words.generic)
        // In either case, but for the last rule.
        #expect(AuthWords.signInErrorWords("ACCESS_DENIED") == Words.cancelled)
        #expect(AuthWords.signInErrorWords("Timed Out") == Words.unavailable)
        #expect(AuthWords.signInErrorWords("timedout") == Words.unavailable)
        #expect(AuthWords.signInErrorWords("vite_backend_url") == Words.generic)
    }

    @Test func theWords() {
        #expect(Words.cancelled == "Sign-in was cancelled. Try again when you\u{2019}re ready.")
        #expect(Words.expired == "That sign-in link has expired or was already used. Sign in again.")
        #expect(Words.unavailable == "Your account\u{2019}s host isn\u{2019}t answering right now. Try again in a moment.")
        #expect(Words.notSetUp == "Sign-in isn\u{2019}t set up on this copy of the app yet.")
        #expect(Words.generic == "Couldn\u{2019}t sign you in. Try again.")
        #expect(AuthWords.noHandle == "Type your handle, like alex.bsky.social.")
        // No em dash, no exclamation mark (design spec §7).
        for words in [Words.cancelled, Words.expired, Words.unavailable, Words.notSetUp, Words.generic, AuthWords.noHandle] {
            #expect(!words.contains("\u{2014}") && !words.contains("!"), "\(words)")
        }
    }

    @Test func returnPathFor() {
        // A deep link is kept.
        #expect(AuthWords.returnPathFor("/challenge/did:plc:j/c1") == "/challenge/did:plc:j/c1")
        #expect(AuthWords.returnPathFor("/friends") == "/friends")
        // The sign-in pages go Home, with a query too.
        #expect(AuthWords.returnPathFor("/sign-in") == "/")
        #expect(AuthWords.returnPathFor("/create-account/") == "/")
        #expect(AuthWords.returnPathFor("/sign-in?x=1") == "/")
        // Only paths on this app.
        #expect(AuthWords.returnPathFor("//evil.example") == "/")
        #expect(AuthWords.returnPathFor("https://x") == "/")
        #expect(AuthWords.returnPathFor(nil) == "/")
        // A public page keeps its address and query, without ref; read again at /sign-in, the same address.
        let shared = "\(Paths.profilePath("did:plc:mira"))?ref=alexrivera.bsky.social&tab=x"
        let from = AuthWords.returnPathFor(shared)
        #expect(from == "/profile/did%3Aplc%3Amira?tab=x")
        #expect(AuthWords.returnPathFor(from) == from)
        // The trip's own params go, the sign-in nonce too.
        #expect(AuthWords.returnPathFor("/challenge/did:plc:jonas/c1?ref=jonas&session=t&did=d&error=e") == "/challenge/did:plc:jonas/c1")
        #expect(AuthWords.returnPathFor("/profile/x?signin=abc&tab=1") == "/profile/x?tab=1")
        #expect(AuthWords.returnPathFor("/friends?ref=mira.test") == "/friends")
        // A deep link keeps its query, less the referral code and the callback's own.
        let group = "at://did:plc:j/space/to.atpota.tracker.group/3k"
        let back = AuthWords.returnPathFor("/friends/groups?group=\(URIComponent.encode(group))&ref=mira.test&session=s1&did=did:plc:me")
        #expect(back.hasPrefix("/friends/groups?"))
        let kept = FormURLEncoding.decodeForm(String(back.dropFirst("/friends/groups".count)))
        #expect(kept.count == 1)
        #expect(kept.first?.0 == "group")
        #expect(kept.first?.1 == group)
        // A backslash never names another host: what comes back is a path here.
        #expect(AuthWords.returnPathFor("/\\evil.example/x") == "/x")
        // A dot segment never leaves a path naming another host.
        for path in ["/.//evil.example", "/a/..//evil.example", "/%2e//evil.example"] {
            #expect(AuthWords.returnPathFor(path) == "/", "\(path)")
        }
        #expect(AuthWords.returnPathFor("/friends/./groups") == "/friends/groups")
    }

    /// 11 §11.1's vectors.
    @Test func returnPathForOfTheSpec() {
        for path in [nil, "", "x", "/", "//evil.com/x", "/sign-in", "/sign-in/", "/create-account?x=1", "/.//host", "/a/../sign-in"] as [String?] {
            #expect(AuthWords.returnPathFor(path) == "/", "\(path ?? "nil")")
        }
        #expect(AuthWords.returnPathFor("/profile/mira.test") == "/profile/mira.test")
        #expect(AuthWords.returnPathFor("/friends/groups?group=at%3A%2F%2Fx&ref=me") == "/friends/groups?group=at%3A%2F%2Fx")
        #expect(AuthWords.returnPathFor("/profile/x?session=a&did=b&signin=c&error=d&keep=1") == "/profile/x?keep=1")
        #expect(AuthWords.returnPathFor("/profile/x#hash") == "/profile/x")
        #expect(AuthWords.returnPathFor("/%2e%2e/x") == "/x")
        // The query it keeps is written again as a form.
        #expect(AuthWords.returnPathFor("/a?x=%41+b&y") == "/a?x=A+b&y=")
        #expect(AuthWords.returnPathFor("/a?b c") == "/a?b+c=")
        #expect(AuthWords.returnPathFor("/a?") == "/a")
        #expect(AuthWords.returnPathFor("/a??x=1") == "/a?%3Fx=1")
        // A parameter is the trip's by its decoded name, in its own case.
        #expect(AuthWords.returnPathFor("/x?re%66=1&REF=2") == "/x?REF=2")
        // What a path may not hold is escaped; a tab inside is not there.
        #expect(AuthWords.returnPathFor("/a b") == "/a%20b")
        #expect(AuthWords.returnPathFor("/\t/evil.com/x?y=1") == "/x?y=1")
        // A host no browser reads is no address.
        #expect(AuthWords.returnPathFor("/\\a b/x") == "/")
        #expect(AuthWords.returnPathFor("/\\host:99999/x") == "/")
        #expect(AuthWords.returnPathFor("/\\") == "/")
        // The sign-in pages on another host's path are still the sign-in pages.
        #expect(AuthWords.returnPathFor("/\\evil.example/sign-in") == "/")
    }

    @Test func handles() {
        // A handle loses its @, spaces and case.
        #expect(AuthWords.cleanHandle(" @Alex.bsky.social ") == "alex.bsky.social")
        #expect(AuthWords.cleanHandle(nil) == "")
        // Only one leading @ goes.
        #expect(AuthWords.cleanHandle("@@alex.test") == "@alex.test")
        // A full handle, a DID or nothing passes.
        for raw in ["alex.bsky.social", "did:plc:abc", "", "@Alex.Bsky.Social", "did:plc:x", "https://pds.x"] {
            #expect(AuthWords.handleProblem(raw) == "", "\(raw)")
        }
        #expect(AuthWords.handleProblem(nil) == "")
        // A space, a bare name or a stray character is caught before the redirect.
        #expect(AuthWords.handleProblem("alex bsky") == "A handle has no spaces. It looks like alex.bsky.social.")
        #expect(AuthWords.handleProblem("al_ex.bsky") == "A handle is letters, numbers, dots and dashes, like alex.bsky.social.")
        #expect(AuthWords.handleProblem("al&ex.com") == "A handle is letters, numbers, dots and dashes, like alex.bsky.social.")
        #expect(AuthWords.handleProblem("alex") == "Use your full handle, like alex.bsky.social.")
        #expect(AuthWords.handleProblem(".alex.test") == "Use your full handle, like alex.bsky.social.")
        #expect(AuthWords.handleProblem("alex.test.") == "Use your full handle, like alex.bsky.social.")
    }

    /// 11 §11.2's table.
    @Test func pdsHosts() {
        let hosts = PDSHosts.all
        #expect(hosts.map(\.id) == ["bluesky", "blacksky", "eurosky", "selfhosted"])
        #expect(hosts.map(\.name) == ["Bluesky", "Blacksky", "Eurosky", "self-hosted.social"])
        // The name has a hyphen; the address has none.
        #expect(hosts.map(\.host) == ["https://bsky.social", "https://blacksky.app", "https://eurosky.social", "https://selfhosted.social"])
        #expect(hosts.map(\.region) == ["United States", "United States", "Germany", "United States"])
        #expect(hosts.map(\.recommended) == [true, false, false, false])
        for host in hosts {
            #expect(host.host == "https://\(host.domain)")
            // A host's address signs in as a handle does.
            #expect(AuthWords.handleProblem(host.host) == "")
        }
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var words: [String: String]
        var noHandle: String
        var appName: String
        var errors: [Failure]
        var handles: [Handle]
        var returns: [Return]
        var hosts: [Host]

        struct Failure: Decodable { var raw: String?; var r: String }
        struct Handle: Decodable { var raw: String?; var clean: String; var problem: String }
        struct Return: Decodable { var path: String?; var idna: Bool?; var refused: Bool?; var r: String }
        struct Host: Decodable { var id: String; var name: String; var host: String; var domain: String; var region: String; var recommended: Bool? }
    }

    private static func fixture() throws -> Fixture {
        try JSShellFixture.load("js-shell-auth")
    }

    @Test func wordsAndHostsAreTheWebs() throws {
        let fixture = try Self.fixture()
        #expect(fixture.words == [
            "cancelled": Words.cancelled, "expired": Words.expired, "unavailable": Words.unavailable, "notSetUp": Words.notSetUp, "generic": Words.generic,
        ])
        #expect(AuthWords.noHandle == fixture.noHandle)
        // authWords.js hands the app's name on for "What is [App name]?".
        #expect(AppInfo.name == fixture.appName)
        #expect(PDSHosts.all.count == fixture.hosts.count)
        for (mine, theirs) in zip(PDSHosts.all, fixture.hosts) {
            #expect(mine == PDSHost(id: theirs.id, name: theirs.name, host: theirs.host, domain: theirs.domain, region: theirs.region, recommended: theirs.recommended ?? false))
        }
    }

    @Test func signInErrorWordsMatchJS() throws {
        var rows = Mismatches()
        var said: [String: Int] = [:]
        for row in try Self.fixture().errors {
            said[row.r, default: 0] += 1
            rows.checkText(AuthWords.signInErrorWords(row.raw), row.r, "signInErrorWords(\(JSShellFixture.show(row.raw)))")
        }
        rows.report("AuthWords.signInErrorWords")
        for words in [Words.cancelled, Words.expired, Words.unavailable, Words.notSetUp, Words.generic, ""] {
            #expect(said[words, default: 0] >= 3, "rows that say \(JSShellFixture.show(words))")
        }
    }

    @Test func handlesMatchJS() throws {
        var rows = Mismatches()
        var problems: Set<String> = []
        for row in try Self.fixture().handles {
            problems.insert(row.problem)
            rows.checkText(AuthWords.cleanHandle(row.raw), row.clean, "cleanHandle(\(JSShellFixture.show(row.raw)))")
            rows.checkText(AuthWords.handleProblem(row.raw), row.problem, "handleProblem(\(JSShellFixture.show(row.raw)))")
        }
        rows.report("AuthWords.cleanHandle and handleProblem")
        #expect(problems.count == 4, "the three problems, and none")
    }

    @Test func returnPathForMatchesJS() throws {
        var rows = Mismatches()
        var kept = 0
        var idna = 0
        var apart: [String] = []
        for row in try Self.fixture().returns {
            let got = AuthWords.returnPathFor(row.path)
            let name = "returnPathFor(\(JSShellFixture.show(row.path)))"
            // What comes back is a path on this app, whatever went in.
            #expect(got.utf8.first == UInt8(ascii: "/") && !got.utf8.starts(with: "//".utf8), "\(name) is \(got)")
            if row.idna == true {
                // A host IDNA would read is kept as written (06 §2.15): the
                // answers part only where a browser refuses that host.
                idna += 1
                if row.refused == true {
                    if !got.utf8.elementsEqual(row.r.utf8) { apart.append("\(name): \(got), JS \(row.r)") }
                    continue
                }
            }
            if row.r != "/" { kept += 1 }
            rows.checkText(got, row.r, name)
            // What it answers, it answers again for.
            rows.checkText(AuthWords.returnPathFor(got), got, "\(name), read again")
        }
        rows.report("AuthWords.returnPathFor")
        #expect(kept >= 100, "the rows that keep a path")
        #expect(idna >= 8, "the rows whose host IDNA reads")
        // The one known difference: a host a browser refuses after IDNA
        // (`xn--a`), whose path this still answers.
        #expect(!apart.isEmpty, "no row where a browser refuses a host IDNA reads")
    }
}
