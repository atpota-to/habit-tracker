// The session every `AsyncImage` reads through (docs/ios/port/23-swiftui-xcode27.md
// §6.14): avatars, and the photos an account's host serves by their content's
// own hash, which never change.

import Foundation

enum ImageSession {
    static let shared: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache(memoryCapacity: 32 << 20, diskCapacity: 256 << 20)
        return URLSession(configuration: config)
    }()
}
