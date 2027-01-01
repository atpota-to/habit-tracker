// Net/Public/HostSettings.swift (owner 03; docs/ios/port/03-services.md §1.22,
// §2.7, §3.7): `utils/appViewService.js` and the settings half of
// `utils/plcDirectoryService.js`. Which Bluesky AppView the public reads ask
// and which PLC directory resolves a did:plc: the person's own choice, else
// the defaults. No call site names either host; all go through here.
//
// Read from the device's key-value store on every call, as the web reads
// localStorage, so a change applies to the next request.

import Foundation

public struct HostSettings: Sendable {
    public static let defaultAppView = "https://public.api.bsky.app"
    public static let defaultPLC = "https://plc.directory"
    /// Finding people by name or handle: a community-run index of every
    /// Atmosphere account, which answers Bluesky's own search method, needs no
    /// key and takes 60 questions a minute from one person
    /// (https://typeahead.waow.tech/docs).
    public static let peopleSearch = "https://typeahead.waow.tech"
    public static let appViewKey = "tracker-appview-url"
    public static let plcKey = "tracker-plc-directory-url"
    /// `getAppViewProxyHeader()`: the `atproto-proxy` value that routes a signed-in read to Bluesky's AppView.
    public static let appViewProxyHeader = "did:web:api.bsky.app#bsky_appview"

    private let kv: any KeyValueStore

    public init(kv: any KeyValueStore) {
        self.kv = kv
    }

    /// `getAppViewUrl()`.
    public func appViewURL() -> String {
        stored(Self.appViewKey) ?? Self.defaultAppView
    }

    /// `setAppViewUrl(url)`: trailing `/`s dropped; nil or `""` goes back to the default.
    public func setAppViewURL(_ url: String?) {
        store(url, Self.appViewKey)
    }

    /// `peopleSearchHosts()`: whom a search for people asks, in order: the
    /// index, then the AppView. An AppView chosen on this device is the only
    /// one asked.
    public func peopleSearchHosts() -> [String] {
        let appView = appViewURL()
        return appView == Self.defaultAppView ? [Self.peopleSearch, appView] : [appView]
    }

    /// `getPlcDirectoryUrl()`.
    public func plcDirectoryURL() -> String {
        stored(Self.plcKey) ?? Self.defaultPLC
    }

    /// `setPlcDirectoryUrl(url)`.
    public func setPLCDirectoryURL(_ url: String?) {
        store(url, Self.plcKey)
    }

    /// `buildXrpcUrl(method, params, base)`: a public XRPC read on the AppView, or on `base`.
    public func xrpcURL(_ method: String, _ params: QueryItems = [], at base: String? = nil) -> URL {
        xrpcURL(method, rawQuery: FormURLEncoding.query(items: params), at: base)
    }

    /// `buildPlcDirectoryUrl(did, subPath)`.
    public func plcURL(did: String, subPath: String = "") -> URL {
        let suffix = subPath.isEmpty ? "" : "/" + subPath.drop { $0 == "/" }
        return Self.url("\(plcDirectoryURL())/\(URIComponent.encode(did))\(suffix)")
    }

    /// The same read with its query already written (`getProfiles` repeats `actors=`).
    func xrpcURL(_ method: String, rawQuery: String, at base: String? = nil) -> URL {
        Self.url("\(base ?? appViewURL())/xrpc/\(method)" + (rawQuery.isEmpty ? "" : "?" + rawQuery))
    }

    /// `s.replace(/\/+$/, '')`.
    public static func withoutTrailingSlashes(_ s: String) -> String {
        var bytes = s.utf8[...]
        while bytes.last == UInt8(ascii: "/") { bytes.removeLast() }
        return String(decoding: bytes, as: UTF8.self)
    }

    private func stored(_ key: String) -> String? {
        guard let value = kv.string(forKey: key), !value.isEmpty else { return nil }
        return Self.withoutTrailingSlashes(value)
    }

    private func store(_ url: String?, _ key: String) {
        let value = url.flatMap { $0.isEmpty ? nil : Self.withoutTrailingSlashes($0) }
        kv.setString(value, forKey: key)
    }

    /// A host someone typed may not make an address. The JS finds out when
    /// `fetch` refuses it; so does this: `invalid:` is an address no transport
    /// sends to, and the read fails there as a failed read.
    private static func url(_ text: String) -> URL {
        URL(string: text) ?? unusable
    }

    private static let unusable = URL(string: "invalid:")!
}
