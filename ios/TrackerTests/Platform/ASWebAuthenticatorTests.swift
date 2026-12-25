// The system's sign-in sheet (docs/ios/port/03-services.md §2.5, §3.4; C-15,
// C-135), opened for real over this app on a page this test serves from the
// simulator itself: no host, no account. The sheets are private ones, which
// the system opens without asking anybody first.

import AuthenticationServices
import Foundation
import Network
import Testing
import TrackerKit
import UIKit

@testable import Tracker

/// A web server on this device, with one page that sends the sheet back to the
/// app and another that stays.
private final class FakeHost: Sendable {
    nonisolated static let answer = "to.atpota.tracker://oauth/callback?session=not-a-token&did=did%3Aplc%3Atest"
    private let listener: NWListener

    init() throws {
        listener = try NWListener(using: .tcp)
        listener.newConnectionHandler = { connection in
            connection.start(queue: .main)
            connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { data, _, _, _ in
                let request = String(decoding: data ?? Data(), as: UTF8.self)
                let reply = request.hasPrefix("GET /back ")
                    ? "HTTP/1.1 302 Found\r\nLocation: \(Self.answer)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                    : "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: 11\r\nConnection: close\r\n\r\n<p>Hold</p>"
                connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in connection.cancel() })
            }
        }
        listener.start(queue: .main)
    }

    deinit { listener.cancel() }

    func url(_ path: String) async throws -> URL {
        for _ in 0..<500 {
            if let port = listener.port?.rawValue, port != 0 { return try #require(URL(string: "http://127.0.0.1:\(port)\(path)")) }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw CancellationError()
    }
}

@MainActor @Suite(.serialized) struct ASWebAuthenticatorTests {
    private static let scheme = NativeCallback.customScheme("to.atpota.tracker")

    /// The host's redirect closes the sheet, and the address is the answer whole.
    @Test(.timeLimit(.minutes(1))) func theHostSendsItBack() async throws {
        let host = try FakeHost()
        let back = try await ASWebAuthenticator(isPrivate: true).authenticate(url: host.url("/back"), callback: Self.scheme)
        #expect(back.absoluteString == FakeHost.answer)
        let trip = CallbackQuery.read(url: back)
        #expect(trip.did == "did:plc:test" && trip.session == "not-a-token")
    }

    /// Whoever asked stops waiting: the sheet goes, and it is a cancelled trip.
    @Test(.timeLimit(.minutes(1))) func givingUpTakesTheSheetDown() async throws {
        let host = try FakeHost(), url = try await host.url("/hold")
        let web = ASWebAuthenticator(isPrivate: true)
        let trip = Task { try await web.authenticate(url: url, callback: Self.scheme) }
        try await Task.sleep(for: .seconds(1))
        trip.cancel()
        await #expect(throws: WebAuthError.cancelled) { try await trip.value }
        // Cancelled before it began, it opens nothing.
        let never = Task { try await web.authenticate(url: url, callback: Self.scheme) }
        never.cancel()
        await #expect(throws: WebAuthError.cancelled) { try await never.value }
        // And the next one opens.
        let back = try await web.authenticate(url: host.url("/back"), callback: Self.scheme)
        #expect(back.absoluteString == FakeHost.answer)
    }

    /// One sheet at a time: a second trip ends the first.
    @Test(.timeLimit(.minutes(1))) func aSecondTripEndsTheFirst() async throws {
        let host = try FakeHost(), url = try await host.url("/hold")
        let web = ASWebAuthenticator(isPrivate: true)
        let first = Task { try await web.authenticate(url: url, callback: Self.scheme) }
        try await Task.sleep(for: .seconds(1))
        let second = Task { try await web.authenticate(url: url, callback: Self.scheme) }
        await #expect(throws: WebAuthError.cancelled) { try await first.value }
        second.cancel()
        await #expect(throws: WebAuthError.cancelled) { try await second.value }
    }

    /// What the system says, in the one asking's words.
    @Test func whatTheSystemSays() throws {
        let address = try #require(URL(string: FakeHost.answer))
        #expect(ASWebAuthenticator.result(address, nil) == .success(address))
        #expect(ASWebAuthenticator.result(nil, ASWebAuthenticationSessionError(.canceledLogin)) == .failure(.cancelled))
        #expect(ASWebAuthenticator.result(nil, nil) == .failure(.failed("The sign-in came back with nothing.")))
        let refused = ASWebAuthenticator.result(nil, ASWebAuthenticationSessionError(.presentationContextInvalid))
        guard case .failure(.failed(let words)) = refused else { Issue.record("\(refused)"); return }
        #expect(!words.isEmpty)
        // Whatever the system's words are, the page has its own for them.
        #expect(!AuthWords.signInErrorWords(words).isEmpty)
    }
}
