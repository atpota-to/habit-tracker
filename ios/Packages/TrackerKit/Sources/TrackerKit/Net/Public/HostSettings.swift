// Where the public hosts are (03 §1.2, §1.3, §2.7, §2.8.15, §3.7):
// appViewService.js and plcDirectoryService.js. The public Bluesky
// AppView answers profiles, handles and follows; the PLC directory answers
// a did:plc's DID document. Neither needs a sign-in.
//
// Each is the web's default unless the device holds an override under the
// web's localStorage key. An override is read on every call, never kept,
// and every "/" at its end comes off when it is written and again when it
// is read. Nothing in the app sets one today: the setters are the web's,
// kept so a build can be pointed at another host. A call site never names
// either host (CLAUDE.md "Identity"); it goes through these.
//
// One difference from the JS (03 §3.7 records it): `xrpcURL` and
// `plcURL` answer nil where the text they build is no http or https
// address with a host (an override that is not one, or one of only "/"s).
// The JS builds the same text and its `fetch` then throws a TypeError (in
// a browser a text with no host is read against the page's own address,
// which the app has none of); the readers here throw `URLError(.badURL)`
// for a nil, which reads the same way: a request that got no answer.

import Foundation

public struct HostSettings: Sendable {
    /// appViewService.js#DEFAULT_APPVIEW.
    public static let defaultAppView = "https://public.api.bsky.app"
    /// plcDirectoryService.js#DEFAULT_PLC_DIRECTORY_URL.
    public static let defaultPLC = "https://plc.directory"
    /// `APPVIEW_KEY`, the override's localStorage key.
    public static let appViewKey = "tracker-appview-url"
    /// `PLC_KEY`.
    public static let plcKey = "tracker-plc-directory-url"
    /// appViewService.js#getAppViewProxyHeader: the `X-Atproto-Proxy` value
    /// that sends a signed-in read to Bluesky's AppView. A constant, never
    /// the override. Its one literal is `AppViewProxy.header`
    /// (Net/BFF/RepoAgent.swift), which the repo agent's Bluesky calls send.
    public static let appViewProxyHeader = AppViewProxy.header

    private let kv: any KeyValueStore

    /// The overrides are read from `kv` (the App Group's defaults in the
    /// app) at every call.
    public init(kv: any KeyValueStore) {
        self.kv = kv
    }

    // MARK: The hosts

    /// getAppViewUrl: the override with every "/" at its end taken off, or
    /// the default when there is none (or it is empty).
    public func appViewURL() -> String {
        override(HostSettings.appViewKey) ?? HostSettings.defaultAppView
    }

    /// setAppViewUrl: keeps `url` with every "/" at its end taken off, or
    /// removes the override for nil or "".
    public func setAppViewURL(_ url: String?) {
        setOverride(url, HostSettings.appViewKey)
    }

    /// getPlcDirectoryUrl, as `appViewURL()`.
    public func plcDirectoryURL() -> String {
        override(HostSettings.plcKey) ?? HostSettings.defaultPLC
    }

    /// setPlcDirectoryUrl, as `setAppViewURL(_:)`.
    public func setPLCDirectoryURL(_ url: String?) {
        setOverride(url, HostSettings.plcKey)
    }

    // MARK: Addresses

    /// buildXrpcUrl: `<AppView>/xrpc/<method>?<params>`, with no "?" when no
    /// parameter is left. The parameters are form-encoded in their order
    /// (03 §2.1): a nil value is dropped, `""`, `0` and `false` are kept, a
    /// list is joined with commas. `method` is put in as it is.
    public func xrpcURL(_ method: String, _ params: QueryItems = []) -> URL? {
        HostSettings.address(xrpcText(method, params))
    }

    /// buildPlcDirectoryUrl: `<PLC>/<encodeURIComponent(did)>`, then "/" and
    /// `subPath` without the "/"s it starts with, when `subPath` is not
    /// empty. `subPath` is put in as it is.
    public func plcURL(did: String, subPath: String = "") -> URL? {
        HostSettings.address(plcText(did: did, subPath: subPath))
    }

    /// The text `xrpcURL` reads: buildXrpcUrl's string.
    func xrpcText(_ method: String, _ params: QueryItems) -> String {
        let query = FormURLEncoding.query(items: params)
        return appViewURL() + "/xrpc/" + method + (query.isEmpty ? "" : "?" + query)
    }

    /// The text `plcURL` reads: buildPlcDirectoryUrl's string.
    func plcText(did: String, subPath: String) -> String {
        let suffix = subPath.isEmpty ? "" : "/" + HostSettings.droppingSlashes(subPath, atEnd: false)
        return plcDirectoryURL() + "/" + URIComponent.encode(did) + suffix
    }

    /// The URL `fetch(text)` would request: nil unless the text is an
    /// absolute http or https address with a host. Every public read here
    /// goes through it.
    static func address(_ text: String) -> URL? {
        guard let url = URL(string: text), let scheme = url.scheme, let host = url.host(percentEncoded: true), !host.isEmpty else { return nil }
        let lowered = JSText.lowercased(scheme)
        return lowered == "https" || lowered == "http" ? url : nil
    }

    // MARK: Private

    /// `const v = localStorage.getItem(key); if (v) return v.replace(/\/+$/, '')`.
    /// A value that was only "/"s reads as "", as it does on the web.
    private func override(_ key: String) -> String? {
        guard let held = kv.string(forKey: key), !held.isEmpty else { return nil }
        return HostSettings.droppingSlashes(held, atEnd: true)
    }

    /// `if (url) localStorage.setItem(key, url.replace(/\/+$/, '')) else localStorage.removeItem(key)`.
    private func setOverride(_ url: String?, _ key: String) {
        guard let url, !url.isEmpty else {
            kv.setString(nil, forKey: key)
            return
        }
        kv.setString(HostSettings.droppingSlashes(url, atEnd: true), forKey: key)
    }

    /// `s.replace(/\/+$/, '')` (at the end) or `s.replace(/^\/+/, '')` (at
    /// the start): every "/" there. The regex's `$` is the end of the text
    /// only, so a "/" before a final line feed stays.
    private static func droppingSlashes(_ s: String, atEnd: Bool) -> String {
        let slash = UInt8(ascii: "/")
        var bytes = Array(s.utf8)
        if atEnd {
            while bytes.last == slash { bytes.removeLast() }
        } else {
            let lead = bytes.prefix { $0 == slash }.count
            bytes.removeFirst(lead)
        }
        // "/" is one byte of its own in UTF-8, so the rest is still UTF-8.
        return String(decoding: bytes, as: UTF8.self)
    }
}
