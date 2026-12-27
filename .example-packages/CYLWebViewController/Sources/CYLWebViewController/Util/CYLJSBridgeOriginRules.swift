//
//  CYLJSBridgeOriginRules.swift
//  CYLWebViewController
//
//  [EN] Origin rules for the frames that may use the bridge: the same rules as `allowedOriginRules` of the Android library
//       ("*", "https://example.com", "https://*.example.com", a scheme alone such as "https://").
//  [CN] 可以使用桥的 frame 的来源规则：与 Android 库的 `allowedOriginRules` 规则相同
//       （"*"、"https://example.com"、"https://*.example.com"、只有协议如 "https://"）。
//

import Foundation

enum CYLJSBridgeOriginRules {

    /// [EN] True when one rule matches the origin. `port` 0 means the default port of the scheme (as WKSecurityOrigin reports it).
    /// [CN] 任一规则匹配该来源时为 true。`port` 为 0 表示协议的默认端口（与 WKSecurityOrigin 的报告一致）。
    static func matches(_ rules: [String], scheme: String, host: String, port: Int) -> Bool {
        if rules.contains("*") {
            return true
        }
        let scheme = scheme.lowercased()
        let host = host.lowercased()
        let effectivePort = port == 0 ? defaultPort(of: scheme) : port
        return rules.contains { matchesRule($0, scheme: scheme, host: host, port: effectivePort) }
    }

    /// [EN] True when the host of one rule matches `host` (a cookie domain, with or without a leading dot); scheme
    ///      and port are not compared. "*" and a scheme alone match nothing here.
    /// [CN] 任一规则的主机部分匹配 `host`（cookie 的 domain，可带前导点）时为 true；不比较协议与端口。
    ///      "*" 与只有协议的规则在这里不匹配任何主机。
    static func hostMatches(_ rules: [String], host: String) -> Bool {
        var host = host.lowercased()
        if host.hasPrefix(".") {
            host.removeFirst()
        }
        return rules.contains { rule in
            guard let pattern = parse(rule), !pattern.host.isEmpty else {
                return false
            }
            if pattern.host.hasPrefix("*.") {
                let suffix = String(pattern.host.dropFirst(1))
                return host.hasSuffix(suffix) && host.count > suffix.count
            }
            return pattern.host == host
        }
    }

    private static func matchesRule(_ rule: String, scheme: String, host: String, port: Int) -> Bool {
        guard let pattern = parse(rule), pattern.scheme == scheme else {
            return false
        }
        // [EN] A scheme alone: every URL of that scheme. [CN] 只有协议：该协议的所有 URL。
        if pattern.host.isEmpty {
            return true
        }
        if (pattern.port ?? defaultPort(of: pattern.scheme)) != port {
            return false
        }
        if pattern.host.hasPrefix("*.") {
            let suffix = String(pattern.host.dropFirst(1))
            return host.hasSuffix(suffix) && host.count > suffix.count
        }
        return pattern.host == host
    }

    private static func parse(_ rule: String) -> (scheme: String, host: String, port: Int?)? {
        guard let separator = rule.range(of: "://"), separator.lowerBound != rule.startIndex else {
            return nil
        }
        let scheme = rule[rule.startIndex..<separator.lowerBound].lowercased()
        var authority = String(rule[separator.upperBound...])
        if let slash = authority.firstIndex(of: "/") {
            authority = String(authority[authority.startIndex..<slash])
        }
        if authority.isEmpty {
            return (scheme, "", nil)
        }
        if let colon = authority.lastIndex(of: ":"), let port = Int(authority[authority.index(after: colon)...]) {
            return (scheme, authority[authority.startIndex..<colon].lowercased(), port)
        }
        return (scheme, authority.lowercased(), nil)
    }

    private static func defaultPort(of scheme: String) -> Int {
        switch scheme {
        case "http": return 80
        case "https": return 443
        default: return 0
        }
    }
}
