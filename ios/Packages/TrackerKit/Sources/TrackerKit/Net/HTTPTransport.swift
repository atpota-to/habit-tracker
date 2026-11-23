// The ordered query parameters of an XRPC or BFF call (00 §3.6, 03 §3.3).
//
// K1.1 wrote these two declarations, which `FormURLEncoding.query(items:)`
// needs. The rest of this file (HTTPMethod, HTTPRequest, HTTPResponse,
// HTTPTransport, URLSessionTransport) is 03's and is added with the network
// layer.

/// One query parameter's value. JS `String(v)` of each: a number in decimal,
/// `true` / `false`, an array as its items joined by commas.
public enum QueryValue: Sendable, Hashable {
    case string(String), int(Int), bool(Bool), list([String])
}

/// Query parameters in the order they are sent. A nil value drops the pair,
/// as the JS drops `null` and `undefined` (`v != null`); `""`, `0` and
/// `false` are kept.
public typealias QueryItems = [(String, QueryValue?)]
