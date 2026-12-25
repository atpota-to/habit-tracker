// The session every `AsyncImage` reads through (docs/ios/port/23-swiftui-xcode27.md
// §6.14): avatars, and the photos an account's host serves by their content's
// own hash, which never change.
//
// A picture is on whatever host its owner chose. It is asked for with nothing
// of whoever looks: no cookie is kept from a host or sent to one, so none can
// tell two of its pictures were seen on the same phone, or that two accounts
// are here.

import Foundation

enum ImageSession {
    static let shared: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 32 << 20, diskCapacity: 256 << 20)
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        return URLSession(configuration: config)
    }()

    /// The pictures seen as an account that was signed out of here.
    static func forgetSeen(_ session: URLSession) {
        session.configuration.urlCache?.removeAllCachedResponses()
    }
}
