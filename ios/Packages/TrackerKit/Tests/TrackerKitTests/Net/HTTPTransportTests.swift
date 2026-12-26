// 03-services.md §3.3: the response's readings, and `URLSessionTransport`
// over a stub `URLProtocol`, so nothing here reaches a network. The stub half
// is Darwin's: corelibs' URLSession redirects inside its own HTTP protocol.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

struct HTTPTransportTests {
    @Test func headersByAnyCase() {
        let r = HTTPResponse(status: 200, headers: ["Content-Range": "*/2", "X-A": "1"])
        #expect(r.headers == ["content-range": "*/2", "x-a": "1"])
        #expect(r.header("CONTENT-RANGE") == "*/2")
        #expect(r.header("x-b") == nil)
    }

    @Test func bodies() throws {
        #expect(HTTPResponse(status: 200, body: Data([0xEF, 0xBB, 0xBF, 0x7B, 0x7D])).text == "{}")
        #expect(HTTPResponse(status: 200, body: Data([0x61, 0xFF])).text == "a\u{FFFD}")
        #expect(try HTTPResponse(status: 200, body: Data("[1]".utf8)).json() == [1])
        #expect(throws: DecodingError.self) { try HTTPResponse(status: 200, body: Data("<p>".utf8)).json() }
        #expect(throws: DecodingError.self) { try HTTPResponse(status: 200).json() }
    }

    @Test(arguments: [(199, false), (200, true), (204, true), (299, true), (300, false), (404, false)])
    func ok(_ status: Int, _ ok: Bool) {
        #expect(HTTPResponse(status: status).ok == ok)
    }

    @Test func nothingIsKept() {
        let c = URLSessionTransport.configuration()
        #expect(c.httpCookieStorage == nil)
        #expect(!c.httpShouldSetCookies)
        #expect(c.urlCredentialStorage == nil)
        #expect(c.urlCache == nil)
    }

    @Test(arguments: [
        ("https://a.example/x", "https://a.example/y", true), ("https://a.example/x", "https://A.example:443/y", true),
        ("https://a.example/x", "https://b.example/x", false), ("https://a.example/x", "http://a.example/x", false),
        ("https://a.example/x", "https://a.example:8443/x", false),
    ])
    func aTokenStaysOnItsOrigin(_ from: String, _ to: String, _ kept: Bool) throws {
        var last = URLRequest(url: try #require(URL(string: from)))
        last.setValue("Bearer t", forHTTPHeaderField: "Authorization")
        var next = URLRequest(url: try #require(URL(string: to)))
        next.setValue("1", forHTTPHeaderField: "X-A")
        // `URLSession` hands the next request over without the header; another Foundation may leave it.
        for handed in [nil, "Bearer t"] {
            next.setValue(handed, forHTTPHeaderField: "Authorization")
            let r = URLSessionTransport.redirected(next, from: last)
            #expect(r.value(forHTTPHeaderField: "Authorization") == (kept ? "Bearer t" : nil))
            #expect(r.value(forHTTPHeaderField: "X-A") == "1")
        }
        // Once it has left, coming back doesn't bring it back.
        last.setValue(nil, forHTTPHeaderField: "Authorization")
        #expect(URLSessionTransport.redirected(next, from: last).value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test(arguments: ["file:///etc/hosts", "data:text/plain,hi", "invalid:", "x.example/a"])
    func onlyWebAddresses(_ address: String) async throws {
        let url = try #require(URL(string: address))
        await #expect(throws: URLError(.unsupportedURL)) {
            try await URLSessionTransport().send(HTTPRequest(method: .GET, url: url))
        }
    }

    #if canImport(Darwin)
    /// Answers for the hosts a test registers; each test uses a host of its own.
    final class Stub: URLProtocol, @unchecked Sendable {
        enum Answer: Sendable {
            case status(Int, [String: String], String)
            /// The answer itself comes only where nobody follows it: finished
            /// while the next is on its way, it can end the whole request.
            case redirect(String, isHeld: Bool = false)
            case error(URLError.Code)
            case silence
            /// Goes on for as long as it is listened to, a megabyte at a time.
            case endless
        }

        private let isStopped = Mutex(false)

        /// The megabytes the last endless answer sent.
        static let sent = Mutex(0)
        static let handlers = Mutex<[String: @Sendable (URLRequest) -> Answer]>([:])

        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func stopLoading() { isStopped.withLock { $0 = true } }

        override func startLoading() {
            guard let url = request.url, let handler = Self.handlers.withLock({ $0[url.host() ?? ""] }) else {
                client?.urlProtocol(self, didFailWithError: URLError(.cannotFindHost))
                return
            }
            func respond(_ status: Int, _ headers: [String: String], _ body: String) {
                guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else { return }
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
            switch handler(request) {
            case .status(let status, let headers, let body): respond(status, headers, body)
            case .error(let code): client?.urlProtocol(self, didFailWithError: URLError(code))
            case .silence: break
            case .endless:
                Self.sent.withLock { $0 = 0 }
                guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [:]) else { return }
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                Thread.detachNewThread { [self] in
                    let more = Data(repeating: 0x20, count: 1 << 20)
                    // Far past any limit, should nobody stop it.
                    while !isStopped.withLock({ $0 }), Self.sent.withLock({ $0 += 1; return $0 }) < 512 {
                        client?.urlProtocol(self, didLoad: more)
                        usleep(1000)
                    }
                    client?.urlProtocolDidFinishLoading(self)
                }
            case .redirect(let to, let isHeld):
                guard let target = URL(string: to),
                      let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: "HTTP/1.1", headerFields: ["Location": to]) else { return }
                var next = request
                next.url = target
                // As the real one does: a redirect loses the header, whatever its origin.
                next.setValue(nil, forHTTPHeaderField: "Authorization")
                client?.urlProtocol(self, wasRedirectedTo: next, redirectResponse: response)
                if isHeld {
                    if url.host() == "later.example" { usleep(10_000) }
                    respond(302, ["Location": to], "")
                }
            }
        }
    }

    private func transport(_ hosts: [String: @Sendable (URLRequest) -> Stub.Answer], maxBody: Int = URLSessionTransport.maxBody) -> URLSessionTransport {
        Stub.handlers.withLock { $0.merge(hosts) { _, new in new } }
        let c = URLSessionTransport.configuration()
        c.protocolClasses = [Stub.self]
        return URLSessionTransport(configuration: c, maxBody: maxBody)
    }

    private func url(_ s: String) throws -> URL { try #require(URL(string: s)) }

    @Test func aRequestAndItsAnswer() async throws {
        let net = transport(["send.example": { request in
            let sent = "\(request.httpMethod ?? "") \(request.value(forHTTPHeaderField: "X-A") ?? "") \(request.url?.query() ?? "")"
            return .status(404, ["X-B": "2"], sent)
        }])
        let r = try await net.send(HTTPRequest(method: .POST, url: url("https://send.example/p?a=x+y&b=%2B"), headers: ["X-A": "1"], body: Data("{}".utf8)))
        #expect(r.status == 404)
        #expect(r.header("X-B") == "2")
        #expect(r.text == "POST 1 a=x+y&b=%2B")
    }

    @Test func aRequestAsSent() throws {
        let r = URLSessionTransport.urlRequest(HTTPRequest(method: .HEAD, url: try url("https://a.example"), headers: ["A": "b"], timeout: 8))
        #expect(r.httpMethod == "HEAD")
        #expect(r.timeoutInterval == 8)
        #expect(r.value(forHTTPHeaderField: "A") == "b")
        #expect(r.httpBody == nil)
        #expect(!r.httpShouldHandleCookies)
    }

    @Test func noAnswerThrows() async throws {
        let net = transport(["down.example": { _ in .error(.notConnectedToInternet) }])
        let request = HTTPRequest(method: .GET, url: try url("https://down.example"))
        let error = await #expect(throws: URLError.self) { try await net.send(request) }
        #expect(error?.code == .notConnectedToInternet)
    }

    @Test func aTimeout() async throws {
        let net = transport(["slow.example": { _ in .silence }])
        let request = HTTPRequest(method: .GET, url: try url("https://slow.example"), timeout: 0.05)
        let error = await #expect(throws: URLError.self) { try await net.send(request) }
        #expect(error?.code == .timedOut)
    }

    /// Anyone's DID document names a host, and its answer may never end.
    @Test func anAnswerWithoutAnEnd() async throws {
        let net = transport(["endless.example": { _ in .endless }])
        let request = HTTPRequest(method: .GET, url: try url("https://endless.example"))
        let error = await #expect(throws: URLError.self) { try await net.send(request) }
        #expect(error?.code == .dataLengthExceedsMaximum)
        // It is let go of there, not read to wherever it would have stopped.
        try await Task.sleep(for: .milliseconds(100))
        #expect(Stub.sent.withLock { $0 } < 256)
    }

    @Test func asLongAsAnAnswerMayBe() async throws {
        let net = transport(["ten.example": { _ in .status(200, [:], "0123456789") }], maxBody: 10)
        #expect(try await net.send(HTTPRequest(method: .GET, url: url("https://ten.example"))).text == "0123456789")
        let less = transport(["ten.example": { _ in .status(200, [:], "0123456789") }], maxBody: 9)
        await #expect(throws: URLError(.dataLengthExceedsMaximum)) {
            try await less.send(HTTPRequest(method: .GET, url: url("https://ten.example")))
        }
    }

    @Test func cancelledBeforeItIsSent() async throws {
        let net = transport(["held.example": { _ in .silence }])
        let request = HTTPRequest(method: .GET, url: try url("https://held.example"))
        for _ in 0 ..< 50 {
            let task = Task { try await net.send(request) }
            task.cancel()
            await #expect(throws: CancellationError.self) { try await task.value }
        }
    }

    @Test func anAnswerBeforeItsTimeout() async throws {
        let net = transport(["quick.example": { _ in .status(200, [:], "ok") }])
        let r = try await net.send(HTTPRequest(method: .GET, url: url("https://quick.example"), timeout: 30))
        #expect(r.text == "ok")
    }

    @Test(arguments: [nil, 30] as [TimeInterval?])
    func cancelling(_ timeout: TimeInterval?) async throws {
        let net = transport(["held.example": { _ in .silence }])
        let request = HTTPRequest(method: .GET, url: try url("https://held.example"), timeout: timeout)
        let task = Task { try await net.send(request) }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test(arguments: ["now", "later"]) func zLoop(how: String) async throws {
        let net = transport(["\(how).example": { _ in .redirect("https://landed.example/", isHeld: true) }])
        let to = try url("https://\(how).example/")
        let bad = await withTaskGroup(of: [String].self) { group in
            for _ in 0..<24 {
                group.addTask {
                    var bad: [String] = []
                    for _ in 0..<150 {
                        do {
                            let r = try await net.send(HTTPRequest(method: .GET, url: to, headers: [:], timeout: 5, followRedirects: false))
                            if r.status != 302 { bad.append("status \(r.status)") }
                        } catch { bad.append("\((error as NSError).code)") }
                        if bad.count > 2 { break }
                    }
                    return bad
                }
            }
            return await group.reduce(into: [String: Int]()) { sum, one in for x in one { sum[x, default: 0] += 1 } }
        }
        print("ZLOOP", how, bad)
    }

    @Test func redirects() async throws {
        let seen: @Sendable (URLRequest) -> Stub.Answer = {
            .status(200, [:], "\($0.url?.host() ?? "") \($0.value(forHTTPHeaderField: "Authorization") ?? "none")")
        }
        let net = transport([
            "away.example": { _ in .redirect("https://landed.example/") }, "landed.example": seen,
            "same.example": { $0.url?.path() == "/new" ? seen($0) : .redirect("https://same.example/new") },
            "round.example": { $0.url?.path() == "/new" ? seen($0) : .redirect("https://trip.example/") },
            "trip.example": { _ in .redirect("https://round.example/new") },
            "held.example": { _ in .redirect("https://landed.example/", isHeld: true) },
        ])
        func send(_ address: String, follow: Bool) async throws -> HTTPResponse {
            try await net.send(HTTPRequest(method: .GET, url: url(address), headers: ["Authorization": "Bearer t"], followRedirects: follow))
        }
        #expect(try await send("https://away.example/", follow: true).text == "landed.example none")
        #expect(try await send("https://same.example/old", follow: true).text == "same.example Bearer t")
        #expect(try await send("https://round.example/old", follow: true).text == "round.example none")
        let held = try await send("https://held.example/", follow: false)
        #expect(held.status == 302)
        #expect(held.header("location") == "https://landed.example/")
    }
    #endif
}
