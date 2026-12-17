// Net/HTTPTransport.swift (owner 03; docs/ios/port/00-conventions.md §3.6).
//
// Only the query values live here so far: `FormURLEncoding.query(items:)`
// (Util/Core, K1.1) serializes them. 03's `HTTPMethod`, `HTTPRequest`,
// `HTTPResponse`, the `HTTPTransport` protocol and `URLSessionTransport` join
// this file when the network layer is ported (K3).

import Foundation

/// One XRPC or PostgREST query parameter as the JS hands it to `URLSearchParams`
/// (`String(v)`): a string, an integer, a boolean (`"true"`/`"false"`) or an
/// array (comma-joined, one value: the BFF proxy splits it, 03 §2.4.5).
public enum QueryValue: Sendable, Hashable {
    case string(String)
    case int(Int)
    case bool(Bool)
    case list([String])

    /// JS `String(v)` of the value.
    public var text: String {
        switch self {
        case let .string(s): return s
        case let .int(n): return String(n)
        case let .bool(b): return b ? "true" : "false"
        case let .list(items): return items.joined(separator: ",")
        }
    }
}

/// Ordered query parameters; a nil value drops the pair (JS `v != null`), while
/// `0`, `false` and `""` are kept.
public typealias QueryItems = [(String, QueryValue?)]
