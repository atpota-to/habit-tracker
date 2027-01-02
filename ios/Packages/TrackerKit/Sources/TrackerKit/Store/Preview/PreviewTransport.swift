// Every host a preview reaches, answered in memory (docs/ios/README.md A4.3):
// the app's backend, the AppView, Bluesky's public one, the PLC directory, the
// people's host, the two catalogues and every picture, as the web's harness
// answers them (`scripts/preview/shoot.mjs#handleBff`, `#handleXrpc` and
// `#stubExternal`; `socialNet.mjs`; `appview.mjs`). Nothing is ever sent: a
// host this doesn't know is answered `{}` here, as there.
//
// A held read never answers, whatever timeout it was given: a launch with
// `-booting` is still on the boot screen when it is looked at.

#if DEBUG
import Foundation
import Synchronization

struct PreviewTransport: HTTPTransport {
    /// The addresses `PreviewWorld.config` names.
    static let backend = "https://bff.preview.test"
    static let appView = "https://appview.preview.test"
    static let webApp = "https://app.preview.test"
    /// `socialFixture.mjs#SOCIAL_PDS`: everyone's host.
    static let pds = "https://pds.preview.test"
    /// `shoot.mjs#SESSION_TOKEN`: no real session's.
    static let sessionToken = "preview-harness-session-token"

    /// `shoot.mjs#ACCOUNT_TOKENS`: another of this device's accounts has its own.
    private static let personToken = "preview-account-"
    static func token(of person: PreviewPerson) -> String { personToken + person.key }

    struct Account: Sendable {
        var did: String
        var handle: String
        var displayName: String
    }

    let host: PreviewHost
    let account: Account
    /// Whether the backend asked for spaces and the host serves them.
    let servesSpaces: Bool
    /// Everyone, when their repos are served (`-social`, or signed out).
    let people: PreviewPeople?
    /// A group's members by name, for when nobody else is served, or not them.
    let members: [PreviewPerson]
    /// The Atmosphere Groups' host, with `-groups`.
    let groups: PreviewGroupHost?
    /// The AppView, with `-social`.
    let appView: Later<PreviewAppView>?
    /// What moderators did, and the account's queue when it is one
    /// (`-moderator`, `-moderated`).
    var moderation: PreviewModeration?
    let catalogues: PreviewCatalogues
    var stripe: PreviewArguments.Stripe?
    var limits: FreeLimits?
    var terms: PreviewArguments.TermsMode?
    var email: PreviewArguments.EmailMode?
    /// The address the backend keeps.
    static let emailAddress = "alex@example.com"

    /// Made when it is first asked for, once: indexing four thousand records
    /// has no place in a launch that never reads them.
    final class Later<Value: Sendable>: Sendable {
        private let value = Mutex<Value?>(nil)
        private let make: @Sendable () -> Value

        init(_ make: @escaping @Sendable () -> Value) {
            self.make = make
        }

        func get() -> Value {
            value.withLock { value in
                if let made = value { return made }
                let made = make()
                value = made
                return made
            }
        }
    }

    @concurrent func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        try Task.checkCancellation()
        if host.isOffline { throw URLError(.notConnectedToInternet) }
        guard let answer = answer(request) else {
            if host.isOffline { throw URLError(.networkConnectionLost) }
            try await PreviewHost.hold()
        }
        return answer
    }

    /// nil: never.
    private func answer(_ request: HTTPRequest) -> HTTPResponse? {
        let ask = Ask(request)
        if ask.base == Self.backend { return backend(ask) }
        if ask.base == Self.appView, let appView, let table = ask.path(after: "/rest/v1/") {
            let index = appView.get()
            return index.mode == .hold ? nil : index.answer(request.method, table, ask.query, body: ask.body, prefer: ask.header("prefer"))
        }
        if ask.base == Self.pds {
            if let method = ask.path(after: "/xrpc/") { return pds(method, ask) }
            if ask.path == "/.well-known/oauth-protected-resource", people != nil {
                return .previewJSON(["resource": .string(Self.pds), "authorization_servers": ["https://bsky.social"]])
            }
        }
        if ask.isPicture { return catalogues.picture(named: ask.path.split(separator: "/").last.map(String.init) ?? "") }
        if ask.path.hasSuffix("/xrpc/buzz.bookhive.searchBooks") { return .previewJSON(catalogues.books(ask["q"] ?? "")) }
        if ask.url.host() == AppConfig.defaultWikidataSparql.host() { return .previewJSON(catalogues.films(ask["query"] ?? ask.form("query") ?? "")) }
        if ask.base == HostSettings.defaultPLC, let people {
            let did = String(ask.path.dropFirst())
            return people[did].map { .previewJSON(.object(Self.didDocument($0))) }
                ?? .previewJSON(["message": .string("DID not registered: \(did)")], status: 404)
        }
        if let method = ask.path(after: "/xrpc/") { return bluesky(method, ask) }
        return .previewJSON([:])
    }

    // MARK: The backend

    private func backend(_ ask: Ask) -> HTTPResponse? {
        switch ask.path {
        case "/oauth/session":
            if host.faults.booting { return nil }
            guard let account = holder(of: ask) else {
                return .previewJSON(["success": false, "error": "Missing or invalid authorization header", "authenticated": false], status: 401)
            }
            guard !host.isErased(account.did) else {
                return .previewJSON(["success": false, "error": "This account's data was deleted", "code": "DATA_DELETED", "authenticated": false], status: 401)
            }
            // The sample account is the moderator, never another of this device's.
            var capabilities: JSONObject = ["spaces": .bool(servesSpaces), "accountDeletion": true,
                                            "moderator": .bool(moderation?.isModerator == true && account.did == self.account.did)]
            capabilities.merge(groups?.capabilities ?? [:]) { $1 }
            var answer: JSONObject = ["authenticated": true, "issuer": "https://bsky.social",
                                      "user": ["did": .string(account.did), "handle": .string(account.handle),
                                               "displayName": .string(account.displayName), "avatar": .null]]
            if let terms {
                capabilities["terms"] = true
                answer["terms"] = ["accepted": .int(host.contact.accepted ?? (terms == .accepted ? Terms.version : 0))]
            }
            if let email {
                capabilities["email"] = true
                answer["email"] = ["held": .bool(email.isHeld)]
            }
            answer["capabilities"] = .object(capabilities)
            return .previewJSON(.object(answer))
        case "/oauth/login":
            return login(ask)
        case "/oauth/logout":
            return .previewJSON(["success": true])
        case "/account/delete":
            return delete(ask)
        case "/account/terms":
            return acceptTerms(ask)
        case "/account/email":
            return emailChoices(ask)
        case "/oauth/step-up":
            // The sample account may write anything.
            return Self.ok(["already": true])
        case "/oauth/upload-blob":
            let bytes = Data(base64Encoded: ask.body["blob"]?.stringValue ?? "") ?? Data()
            let type = ask.body["encoding"]?.stringValue ?? "image/jpeg"
            let cid = host.upload(PreviewHost.Blob(type: type, data: bytes))
            return Self.ok(["blob": ["$type": "blob", "ref": ["$link": .string(cid)], "mimeType": .string(type), "size": .int(max(1, bytes.count))]])
        case "/oauth/proxy":
            let method = ask.header("x-xrpc-method") ?? ""
            return method.hasPrefix("com.atproto.space.") || method.hasPrefix("com.atproto.memberspace.")
                ? space(method, ask) : repo(method, ask)
        case "/spaces/read":
            return readSpace(ask)
        case let path where path.hasPrefix("/groups/"):
            guard let groups else { return Self.fail("Groups are off on this server", "GroupsDisabled", status: 503) }
            let caller: PreviewGroupHost.Call.Caller = ask.header("authorization") == nil ? .nobody : holder(of: ask).map { .person($0.did) } ?? .stranger
            let call = PreviewGroupHost.Call(
                action: String(path.dropFirst("/groups/".count)), method: ask.method, query: ask.query, body: ask.body, caller: caller)
            switch call.isRunningRead ? host.faults.groups : nil {
            case .hold: return nil
            case .error: return Self.fail("The group’s host did not answer (preview -groups error)", "InternalServerError", status: 502)
            case nil: return groups.answer(call)
            }
        case "/moderation/review":
            // The queue, and acting on it (`backend/api/moderation/review.js`).
            guard let moderation, holder(of: ask)?.did == account.did else { return PreviewModeration.notModerator }
            return moderation.review(ask.method, body: ask.body)
        case let path where path.hasPrefix("/moderation/"):
            return .previewJSON(["success": true, "report": ["id": "preview-report"]])
        case "/api/stripe/status" where stripe != nil:
            return support
        case "/api/appstore/account-token" where stripe != nil:
            guard let account = holder(of: ask) else { return .previewJSON(["success": false, "authenticated": false], status: 401) }
            let token = account.did == self.account.did ? SupportInputs.sampleToken : SupportInputs.anothersToken
            return .previewJSON(["success": true, "appAccountToken": .string(token)])
        default:
            // Reminders aren't set up here.
            return Self.ok([:])
        }
    }

    /// `flags.mjs#bffExtra`'s `/api/stripe/status`.
    private var support: HTTPResponse {
        let supporter: JSONValue = switch stripe {
        case .supporter: ["active": true, "tier": "monthly", "source": "stripe", "sources": ["stripe"]]
        case .appstore: ["active": true, "tier": "yearly", "source": "apple", "sources": ["apple"]]
        case .off, .configured, nil: .null
        }
        let free: JSONValue = limits.map { ["trackers": $0.trackers.map { .int($0) } ?? .null, "boards": $0.boards.map { .int($0) } ?? .null] } ?? .null
        return .previewJSON(["success": true, "authenticated": true, "limits": free, "stripeConfigured": .bool(stripe != .off),
                             "appStoreConfigured": .bool(stripe == .appstore), "supporter": supporter, "billing": Self.billing(host.faults.deletion.billing)])
    }

    private static func billing(_ bills: [SupportBill]) -> JSONValue {
        .array(bills.map { ["provider": .string($0.provider), "renews": $0.renews.map(JSONValue.bool) ?? .null, "until": $0.until.map(JSONValue.string) ?? .null] })
    }

    /// `POST /account/delete` (docs/design/account-deletion.md §9.1).
    private func delete(_ ask: Ask) -> HTTPResponse? {
        guard let account = holder(of: ask) else { return Self.fail("Sign in again", "FRONTEND_SESSION_INVALID", status: 401) }
        guard ask.body["did"]?.stringValue == account.did else { return Self.fail("Another account's session", "WRONG_ACCOUNT", status: 409) }
        let kept = ask.body["recordsKept"] == .bool(true)
        let left = AccountDeletion.ours(host.collections(PreviewHost.Repo(did: account.did)))
        guard kept || left.isEmpty else {
            return .previewJSON(["success": false, "error": "Records are left", "code": "RECORDS_LEFT",
                                 "collections": .array(left.map(JSONValue.string))], status: 409)
        }
        switch host.faults.deletion.server {
        case .never: return nil
        case .fails(let status, let code, _): return Self.fail("The backend did not delete (preview)", code, status: status)
        case .works, .goes: break
        }
        host.erase(account.did)
        let billing = host.faults.deletion.billing
        return .previewJSON(["success": true, "again": false, "recordsLeft": [], "support": [
            "stripe": billing.contains { $0.provider == "stripe" } ? "cancelled" : .null, "billing": Self.billing(billing),
        ]])
    }

    /// `flags.mjs#contactAnswer`.
    private func acceptTerms(_ ask: Ask) -> HTTPResponse {
        guard let terms, terms != .fail, let version = ask.body["version"]?.intValue else {
            return .previewJSON(["success": false, "code": "not_configured"], status: 503)
        }
        // The newsletter's tick takes only where an address is kept.
        let news = ask.body["news"] == .bool(true) && email?.isHeld == true
        host.contact.accepted = version
        if news { host.contact.news = true }
        return .previewJSON(["success": true, "accepted": .int(version), "news": .bool(news)])
    }

    private func emailChoices(_ ask: Ask) -> HTTPResponse {
        guard let email, email != .fail else { return .previewJSON(["success": false, "error": "UNAVAILABLE"], status: 503) }
        if ask.method == .POST {
            guard email.isHeld else { return .previewJSON(["success": false, "error": "NO_EMAIL"], status: 409) }
            if let news = ask.body["news"]?.boolValue { host.contact.news = news }
            if let notifications = ask.body["notifications"]?.boolValue { host.contact.notifications = notifications }
        }
        let said = host.contact
        return .previewJSON([
            "success": true, "email": email.isHeld ? .string(Self.emailAddress) : .null, "confirmed": .bool(email.isHeld && email != .unconfirmed),
            "news": .bool(email.isHeld && (said.news ?? (email == .news))), "notifications": .bool(email.isHeld && said.notifications == true),
        ])
    }

    /// Whose session a request carries: the sample account's, or another
    /// person's who signed in on this device (`-accounts`).
    private func holder(of ask: Ask) -> Account? {
        guard let token = ask.header("authorization")?.split(separator: " ").last.map(String.init) else { return nil }
        if token == Self.sessionToken { return account }
        guard token.hasPrefix(Self.personToken) else { return nil }
        let key = token.dropFirst(Self.personToken.count)
        return people?.all.first { $0.key == key }.map { Account(did: $0.did, handle: $0.handle, displayName: $0.displayName) }
    }

    /// The round trip with no account's host in between: the consent page is
    /// an address that already holds the way back (`PreviewAuthenticator`).
    /// Whoever the handle belongs to comes back signed in; anything else is
    /// the sample account.
    private func login(_ ask: Ask) -> HTTPResponse {
        guard let handle = ask["handle"], !handle.isEmpty, let back = ask["redirect_uri"], !back.isEmpty else {
            return .previewJSON(["success": false, "error": "Missing handle or redirect_uri"], status: 400)
        }
        let person = people?.find(handle).flatMap { $0.isYou ? nil : $0 }
        let session = person.map(Self.token(of:)) ?? Self.sessionToken
        let trip = FormURLEncoding.query(items: [("session", .string(session)), ("did", .string(person?.did ?? account.did))])
        let returned = back + (back.contains("?") ? "&" : "?") + trip
        return .previewJSON(["authUrl": .string("\(Self.pds)/oauth/authorize?" + FormURLEncoding.query(items: [("return", .string(returned))]))])
    }

    static func ok(_ data: JSONObject) -> HTTPResponse {
        .previewJSON(["success": true, "data": .object(data)])
    }

    /// The backend says an XRPC failure in its body.
    private static func fail(_ message: String, _ code: String, status: Int = 200) -> HTTPResponse {
        .previewJSON(["success": false, "error": .string(message), "code": .string(code)], status: status)
    }

    private static func noRecord(_ collection: String, _ rkey: String) -> HTTPResponse {
        fail("Could not locate record: \(collection)/\(rkey)", "RecordNotFound")
    }

    /// A page of `rows`, the newest key first, its cursor the last key on it.
    private static func page(_ rows: [RepoRecord], _ ask: Ask) -> (rows: ArraySlice<RepoRecord>, cursor: String?) {
        let limit = max(1, min(100, ask["limit"].flatMap(Int.init) ?? 50))
        let reverse = ask["reverse"] == "true"
        var rows = reverse ? rows.reversed() : rows
        if let cursor = ask["cursor"], !cursor.isEmpty { rows.removeAll { reverse ? $0.rkey <= cursor : $0.rkey >= cursor } }
        let page = rows.prefix(limit)
        return (page, rows.count > limit ? page.last?.rkey : nil)
    }

    private static func listed(_ page: (rows: ArraySlice<RepoRecord>, cursor: String?)) -> JSONObject {
        var out: JSONObject = ["records": .array(page.rows.map { .object(row($0)) })]
        if let cursor = page.cursor { out["cursor"] = .string(cursor) }
        return out
    }

    private static func row(_ r: RepoRecord) -> JSONObject {
        ["uri": .string(r.uri), "cid": r.cid.map(JSONValue.string) ?? .null, "value": .object(r.value)]
    }

    /// `com.atproto.repo.*`, on the account's own host.
    private func repo(_ method: String, _ ask: Ask) -> HTTPResponse? {
        let account = holder(of: ask) ?? account
        let named = ask["repo"] ?? ask.body["repo"]?.stringValue ?? account.did
        guard named == account.did || named == account.handle || !method.hasPrefix("com.atproto.repo.") else {
            return Self.fail("Could not find repo: \(named)", "InvalidRequest", status: 400)
        }
        let mine = PreviewHost.Repo(did: account.did)
        let collection = ask["collection"] ?? ask.body["collection"]?.stringValue ?? ""
        if method.hasSuffix("listRecords") || method.hasSuffix("describeRepo"),
           case .fails(let status, let code, _) = host.faults.deletion.read(gone: host.gone) {
            return Self.fail("The PDS did not answer (preview -deletes silent)", code, status: status)
        }
        switch method {
        case "com.atproto.repo.listRecords":
            switch host.firstLoad(of: collection, in: account.did) {
            case .holds: return nil
            case .fails: return Self.fail(PreviewHost.firstLoadFailure, "UpstreamFailure", status: 503)
            case .answers: return Self.ok(Self.listed(Self.page(host.records(mine, collection), ask)))
            }
        case "com.atproto.repo.getRecord":
            let rkey = ask["rkey"] ?? ""
            if collection == "app.bsky.actor.profile", let mode = host.faults.bskyProfile {
                return mode == .hold ? nil : Self.fail("The PDS did not answer (preview -bsky-profile error)", "UpstreamFailure", status: 503)
            }
            return host.record(mine, collection, rkey).map { Self.ok(Self.row($0)) } ?? Self.noRecord(collection, rkey)
        case "com.atproto.repo.describeRepo":
            return Self.ok(["did": .string(account.did), "handle": .string(account.handle), "didDoc": [:], "handleIsCorrect": true,
                            "collections": .array(host.collections(mine).map(JSONValue.string))])
        case "com.atproto.repo.putRecord", "com.atproto.repo.createRecord":
            let made = host.put(ask.body["record"]?.objectValue ?? [:], in: mine, collection, key(ask))
            return Self.ok(["uri": .string(made.uri), "cid": .string(made.cid ?? ""), "validationStatus": "valid",
                            "commit": ["cid": .string(made.cid ?? ""), "rev": "1"]])
        case "com.atproto.repo.deleteRecord":
            guard host.removeOne(mine, collection, key(ask)) else { return Self.fail("The PDS refused (preview -deletes refused)", "InvalidRequest", status: 400) }
            return Self.ok(["commit": ["cid": "bafyreipreviewdel", "rev": "1"]])
        case "com.atproto.repo.applyWrites":
            let rows = (ask.body["writes"]?.arrayValue ?? []).compactMap(\.objectValue).map {
                (collection: $0["collection"]?.stringValue ?? "", rkey: $0["rkey"]?.stringValue ?? "")
            }
            switch host.removeAll(rows, of: mine) {
            case .never, .goes: return nil
            case .fails(let status, let code, let base):
                return .previewJSON(["success": false, "error": "The PDS refused (preview -deletes)", "code": .string(code), "base": .bool(base)], status: status)
            case .works(let limit):
                var out: JSONObject = ["success": true, "data": ["commit": ["cid": "bafyreipreviewdel", "rev": "1"]]]
                if let limit { out["limit"] = ["limit": .int(limit.limit), "remaining": .int(limit.remaining), "resetIn": .int(limit.resetIn)] }
                return .previewJSON(.object(out))
            }
        case "app.bsky.actor.getProfile":
            return Self.ok(["did": .string(account.did), "handle": .string(account.handle), "displayName": .string(account.displayName),
                            "description": "Headless preview harness fixture.", "followersCount": 0, "followsCount": 0, "postsCount": 0])
        default:
            return Self.ok([:])
        }
    }

    /// The key a write names, or a new one.
    private func key(_ ask: Ask) -> String {
        ask.body["rkey"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? host.ids.tid()
    }

    /// `com.atproto.space.*` and `com.atproto.memberspace.*`.
    private func space(_ method: String, _ ask: Ask) -> HTTPResponse? {
        guard servesSpaces else { return Self.ok([:]) }
        let uri = ask["space"] ?? ask.body["space"]?.stringValue ?? ""
        let repo = PreviewHost.Repo(did: ask["repo"] ?? ask.body["repo"]?.stringValue ?? account.did, space: uri)
        let collection = ask["collection"] ?? ask.body["collection"]?.stringValue ?? ""
        if let no = refusal(method, uri, repo, collection) { return no }
        switch method {
        case "com.atproto.space.listSpaces":
            switch host.faults.deletion.spaces(gone: host.gone) {
            case .never: return nil
            case .fails(let status, let code, _): return Self.fail("The PDS did not answer (preview -deletes no-spaces)", code, status: status)
            case .works, .goes: break
            }
            // One the sign-in's grants don't cover: of every type, or of anyone's personal space.
            let type = ask["spaceType"], authority = ask["spaceDid"]
            guard let type, type != SpaceType.personal.nsid || authority == account.did else {
                return Self.fail("Missing required scope", "ScopeMissingError", status: 403)
            }
            return Self.ok(["spaces": .array(host.spaces.filter { space in
                space.type == type && (authority == nil || SpaceURI.parse(space.uri)?.authority == authority)
            }.map { ["space": .string($0.uri)] })])
        case "com.atproto.space.listRecords":
            var page = Self.listed(Self.page(host.records(repo, collection), ask))
            page["records"] = .array((page["records"]?.arrayValue ?? []).compactMap(\.objectValue).map { row in
                var row = row
                row["rkey"] = row["uri"]?.stringValue?.split(separator: "/").last.map { .string(String($0)) }
                row["collection"] = .string(collection)
                return .object(row)
            })
            return Self.ok(page)
        case "com.atproto.space.getRecord":
            let rkey = ask["rkey"] ?? ""
            return host.record(repo, collection, rkey).map { Self.ok(Self.row($0)) } ?? Self.noRecord(collection, rkey)
        case "com.atproto.space.putRecord", "com.atproto.space.createRecord":
            let made = host.put(ask.body["record"]?.objectValue ?? [:], in: repo, collection, key(ask))
            if repo.did == account.did { host.joined(uri) }
            return Self.ok(["uri": .string(made.uri), "cid": .string(made.cid ?? "")])
        case "com.atproto.space.deleteRecord":
            host.remove(repo, collection, key(ask))
        case "com.atproto.space.createSpace":
            guard let policy = ask.body["policy"]?.objectValue, policy["$type"]?.stringValue?.isEmpty == false else {
                return Self.fail("policy is required", "InvalidRequest", status: 400)
            }
            let type = ask.body["spaceType"]?.stringValue ?? ""
            let skey = ask.body["skey"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? host.ids.tid()
            guard let made = SpaceURI.build(authority: account.did, type: type, skey: skey) else {
                return Self.fail("spaceType is required", "InvalidRequest", status: 400)
            }
            // The key its type's declaration takes: `self`, or a TID.
            guard SpaceType(nsid: type).map({ $0 == .personal ? skey == personalSkey : TID.isTID(skey) }) ?? true else {
                return Self.fail("skey does not match the space type's key", "InvalidRequest", status: 400)
            }
            guard !host.spaces.contains(where: { $0.uri == made }) else {
                return Self.fail("Space already exists", "SpaceAlreadyExists", status: 400)
            }
            host.open([PreviewHost.Space(uri: made, type: type, skey: skey, policy: policy)], members: [made: []])
            return Self.ok(["space": .string(made)])
        case "com.atproto.space.getSpace":
            return Self.ok(["space": .string(uri), "policy": host.policy(of: uri).map(JSONValue.object) ?? .null])
        case "com.atproto.space.updateSpace":
            host.setPolicy(ask.body["policy"]?.objectValue ?? [:], of: uri)
        case "com.atproto.space.deleteSpace":
            host.close(uri)
        case "com.atproto.memberspace.putMembers":
            for member in (ask.body["members"]?.arrayValue ?? []).compactMap(\.objectValue) {
                host.setMember(SpaceMember(did: member["did"]?.stringValue ?? "", read: member["read"] != .bool(false),
                                           write: member["write"] != .bool(false)), of: uri)
            }
        case "com.atproto.memberspace.removeMembers":
            for did in (ask.body["dids"]?.arrayValue ?? []).compactMap(\.stringValue) { host.removeMember(did, of: uri) }
        case "com.atproto.memberspace.listMembers":
            return Self.ok(["members": .array(host.members(of: uri).map {
                ["did": .string($0.did), "read": .bool($0.read), "write": .bool($0.write)]
            })])
        default:
            break
        }
        return Self.ok([:])
    }

    /// What a real host refuses before it looks at anything else: an address
    /// that is no space's, one nobody made, what only the space's own account
    /// may ask, another account's repo, a collection the space's type doesn't
    /// declare. nil to go on. A type that isn't the app's own takes any.
    private func refusal(_ method: String, _ uri: String, _ repo: PreviewHost.Repo, _ collection: String) -> HTTPResponse? {
        guard method != "com.atproto.space.listSpaces", method != "com.atproto.space.createSpace" else { return nil }
        guard let at = SpaceURI.parse(uri), at.spaceUri == uri else { return Self.fail("space must be a valid space URI", "InvalidRequest", status: 400) }
        if Self.isAuthoritys(method), at.authority != account.did {
            return Self.fail("Only the space's own account may ask", "NotAuthorized", status: 403)
        }
        // A first write into someone else's group makes the account's repo there.
        let isWrite = ["putRecord", "createRecord"].contains { method == "com.atproto.space.\($0)" }
        guard host.spaces.contains(where: { $0.uri == uri }) || (isWrite && at.authority != account.did) else {
            return Self.fail("Space not found", "SpaceNotFound", status: 400)
        }
        guard method.hasSuffix("Record") || method.hasSuffix("Records") else { return nil }
        guard repo.did == account.did else { return Self.fail("Not this account's repo: \(repo.did)", "NotAuthorized", status: 403) }
        guard SpaceType(nsid: at.type) == nil || spaceAcceptsCollection(at.type, collection) else {
            return Self.fail("The space type doesn't declare \(collection)", "InvalidRequest", status: 400)
        }
        return nil
    }

    /// What only the account a space is under may ask of it.
    private static func isAuthoritys(_ method: String) -> Bool {
        method.hasPrefix("com.atproto.memberspace.") || ["getSpace", "updateSpace", "deleteSpace"].contains { method == "com.atproto.space.\($0)" }
    }

    /// Everyone's records in one space, which only the backend can read. A
    /// group that publishes its members has them there too, as records of
    /// whoever made it. Refused as `backend/api/spaces/read.js` refuses; an
    /// Atmosphere Group's says who may.
    private func readSpace(_ ask: Ask) -> HTTPResponse {
        let body = ask.body
        func no(_ message: String, _ code: JSONValue = .null) -> HTTPResponse {
            .previewJSON(["success": false, "error": .string(message), "code": code], status: 400)
        }
        guard let space = SpaceURI.parse(body["space"]?.stringValue)?.spaceUri else { return no("A valid space URI is required") }
        let wanted = body["collections"]?.arrayValue?.compactMap(\.stringValue).filter { $0.contains(".") } ?? []
        guard !wanted.isEmpty else { return no("At least one collection is required") }
        switch groups?.reading(space, as: holder(of: ask)?.did) {
        case .allowed: break
        case .refused: return Self.fail("Not authorized to read this space", "NotAuthorized", status: 403)
        case .missing: return no("Space not found", "SpaceNotFound")
        case nil:
            guard !servesSpaces || host.spaces.contains(where: { $0.uri == space }) else { return no("Space not found", "SpaceNotFound") }
        }
        let asked = body["dids"]?.arrayValue?.compactMap(\.stringValue) ?? []
        func isAsked(_ did: String) -> Bool { asked.isEmpty || asked.contains(did) }
        let authors = servesSpaces ? host.authors(in: space).filter(isAsked) : []
        var records = authors.flatMap { did -> [JSONValue] in
            let repo = PreviewHost.Repo(did: did, space: space)
            return wanted.flatMap { nsid in
                host.records(repo, nsid).map { record in
                    var row = Self.row(record)
                    row["rkey"] = .string(record.rkey)
                    row["did"] = .string(did)
                    row["space"] = .string(space)
                    row["collection"] = .string(nsid)
                    return .object(row)
                }
            }
        }
        let member = SpacePublished.member
        if servesSpaces, wanted.contains(member), let maker = SpaceURI.parse(space)?.authority, isAsked(maker),
           host.policy(of: space)?["publishMembers"] == true {
            records += host.members(of: space).map { person in
                ["uri": .string("\(space)/\(maker)/\(member)/\(person.did)"), "cid": "bafyreipreviewmember", "rkey": .string(person.did),
                 "did": .string(maker), "space": .string(space), "collection": .string(member),
                 "value": ["$type": .string(member), "read": .bool(person.read), "write": .bool(person.write)]]
            }
        }
        return Self.ok(["records": .array(records), "members": .array(authors.map(JSONValue.string)), "partial": false, "failures": []])
    }

    // MARK: Everyone else

    private static func didDocument(_ p: PreviewPerson) -> JSONObject {
        ["@context": ["https://www.w3.org/ns/did/v1"], "id": .string(p.did), "alsoKnownAs": [.string("at://\(p.handle)")],
         "verificationMethod": [],
         "service": [["id": "#atproto_pds", "type": "AtprotoPersonalDataServer", "serviceEndpoint": .string(pds)]]]
    }

    private static func refusal(_ error: String, _ message: String, status: Int = 400) -> HTTPResponse {
        .previewJSON(["error": .string(error), "message": .string(message)], status: status)
    }

    /// The people's host: everyone's public repo, the account's own with what
    /// this run has written.
    private func pds(_ method: String, _ ask: Ask) -> HTTPResponse? {
        if method == "com.atproto.sync.getBlob" {
            let cid = ask["cid"] ?? ""
            return host.blob(cid).map { HTTPResponse(status: 200, headers: ["Content-Type": $0.type], body: $0.data) } ?? catalogues.picture(named: cid)
        }
        guard let people else { return .previewJSON([:]) }
        let named = ask["repo"] ?? ""
        let person = people.find(named)
        switch host.peopleRead(of: person?.did, method) {
        case .holds: return nil
        case .fails: return Self.refusal("InternalServerError", "The PDS did not answer (preview --pds error)", status: 502)
        case .answers: break
        }
        guard let person else { return Self.refusal("InvalidRequest", "Could not find repo: \(named)") }
        let repo = PreviewHost.Repo(did: person.did), collection = ask["collection"] ?? ""
        switch method {
        case "com.atproto.repo.getRecord":
            let rkey = ask["rkey"] ?? ""
            return host.record(repo, collection, rkey).map { .previewJSON(.object(Self.row($0))) }
                ?? Self.refusal("RecordNotFound", "Could not locate record: at://\(person.did)/\(collection)/\(rkey)")
        case "com.atproto.repo.listRecords":
            return .previewJSON(.object(Self.listed(Self.page(host.records(repo, collection), ask))))
        case "com.atproto.repo.describeRepo":
            return .previewJSON(["did": .string(person.did), "handle": .string(person.handle), "handleIsCorrect": true,
                                 "didDoc": .object(Self.didDocument(person)), "collections": .array(host.collections(repo).map(JSONValue.string))])
        default:
            return .previewJSON([:])
        }
    }

    private func profile(_ p: PreviewPerson) -> JSONValue {
        let counts = appView?.get().followCounts(p.did)
        var out: JSONObject = ["did": .string(p.did), "handle": .string(p.handle), "followersCount": .int(counts?.followers ?? 0),
                               "followsCount": .int(counts?.follows ?? 0), "postsCount": 0, "indexedAt": "2026-01-01T00:00:00.000Z"]
        if !p.displayName.isEmpty { out["displayName"] = .string(p.displayName) }
        if !p.bio.isEmpty { out["description"] = .string(p.bio) }
        return .object(out)
    }

    /// Bluesky's public AppView.
    private func bluesky(_ method: String, _ ask: Ask) -> HTTPResponse {
        guard let people else {
            switch method {
            case "app.bsky.actor.searchActorsTypeahead":
                return .previewJSON(["actors": []])
            case "app.bsky.actor.getProfiles":
                // A group's list reads as people, and nobody else is known.
                let known = ask.all("actors").compactMap { did in members.first { $0.did == did } }
                return .previewJSON(["profiles": .array(known.map {
                    ["did": .string($0.did), "handle": .string($0.handle), "displayName": .string($0.displayName)]
                })])
            default:
                return .previewJSON([:])
            }
        }
        // Someone only the Atmosphere Groups bring is in no search, but has a name.
        func someone(_ actor: String) -> PreviewPerson? {
            people.find(actor) ?? members.first { $0.did == actor || $0.handle == PreviewPeople.lower(actor) }
        }
        let noProfile = Self.refusal("InvalidRequest", "Profile not found")
        switch method {
        case "app.bsky.actor.getProfiles":
            let actors = ask.all("actors")
            guard actors.count <= 25 else {
                return Self.refusal("InvalidRequest", "actors must not have more than 25 elements (got \(actors.count))")
            }
            return .previewJSON(["profiles": .array(actors.compactMap(someone).map(profile))])
        case "app.bsky.actor.getProfile":
            return someone(ask["actor"] ?? "").map { .previewJSON(profile($0)) } ?? noProfile
        case "app.bsky.actor.searchActorsTypeahead":
            let limit = max(1, min(100, ask["limit"].flatMap(Int.init) ?? 10))
            return .previewJSON(["actors": .array(people.search(ask["q"] ?? ask["term"] ?? "", limit: limit).map(profile))])
        case "app.bsky.graph.getFollows":
            guard let person = people.find(ask["actor"] ?? "") else { return noProfile }
            let page = Self.page(host.records(PreviewHost.Repo(did: person.did), "app.bsky.graph.follow"), ask)
            var out: JSONObject = ["subject": profile(person)]
            out["follows"] = .array(page.rows.compactMap { $0.value["subject"]?.stringValue.flatMap(people.find) }.map(profile))
            if let cursor = page.cursor { out["cursor"] = .string(cursor) }
            return .previewJSON(.object(out))
        case "com.atproto.identity.resolveHandle":
            return people.byHandle(ask["handle"] ?? "").map { .previewJSON(["did": .string($0.did)]) }
                ?? Self.refusal("InvalidRequest", "Unable to resolve handle")
        default:
            return .previewJSON([:])
        }
    }
}

// MARK: - A request

/// A request taken apart.
private struct Ask {
    let method: HTTPMethod
    let url: URL
    /// `https://host`.
    let base: String
    /// Decoded.
    let path: String
    let query: [(String, String)]
    let body: JSONObject
    private let headers: [String: String]
    private let raw: Data?

    init(_ request: HTTPRequest) {
        method = request.method
        url = request.url
        base = "\(url.scheme ?? "")://\(url.host() ?? "")"
        let escaped = url.path(percentEncoded: true)
        path = URIComponent.decode(escaped) ?? escaped
        query = FormURLEncoding.decodeForm(url.query(percentEncoded: true) ?? "")
        headers = Dictionary(request.headers.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { _, last in last })
        raw = request.body
        body = request.body.flatMap { try? TrackerJSON.decode($0) }?.objectValue ?? [:]
    }

    func header(_ name: String) -> String? { headers[name] }

    subscript(name: String) -> String? { query.first { $0.0 == name }?.1 }

    func all(_ name: String) -> [String] { query.filter { $0.0 == name }.map(\.1) }

    /// A value of a form sent as the body.
    func form(_ name: String) -> String? {
        raw.flatMap { data in FormURLEncoding.decodeForm(String(decoding: data, as: UTF8.self)).first { $0.0 == name }?.1 }
    }

    func path(after prefix: String) -> String? {
        path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : nil
    }

    /// Asked for a picture: by what it accepts, or by its name.
    var isPicture: Bool {
        header("accept")?.hasPrefix("image/") == true || path.hasSuffix("/api/og")
            || ["jpg", "jpeg", "png", "gif", "webp", "avif"].contains(url.pathExtension.lowercased())
    }
}

extension HTTPResponse {
    /// An answer in JSON; none for a request that asked for no body.
    static func previewJSON(_ body: JSONValue?, status: Int = 200, headers: [String: String] = [:]) -> HTTPResponse {
        HTTPResponse(status: status, headers: headers.merging(["Content-Type": "application/json", "Cache-Control": "no-store"]) { own, _ in own },
                     body: body.flatMap { try? TrackerJSON.encode($0) } ?? Data())
    }
}

// MARK: - The sign-in sheet

/// The system's web sign-in sheet, for a preview: the consent page's address
/// holds the way back, and this takes it.
public struct PreviewAuthenticator: WebAuthenticator {
    init() {}

    @MainActor public func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
        let trip = FormURLEncoding.decodeForm(url.query(percentEncoded: true) ?? "")
        guard let back = trip.first(where: { $0.0 == "return" }).flatMap({ URL(string: $0.1) }) else { throw URLError(.badURL) }
        return back
    }
}
#endif
