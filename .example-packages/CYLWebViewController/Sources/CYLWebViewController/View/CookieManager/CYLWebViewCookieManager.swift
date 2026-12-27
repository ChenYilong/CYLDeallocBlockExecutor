//
//  CYLWebViewCookieManager.swift
//  CYLJSBridge
//
//  Created by karos li on 2019/7/29.
//  Copyright © 2019 karosli. All rights reserved.
//

import Foundation
import WebKit

@objc(CYLWebViewCookieManager)
public class CYLWebViewCookieManager: NSObject {

    /// [EN] Syncs the cookies of the first (page) request.
    /// [CN] 用于同步首个同步请求的 cookie
    @objc(syncRequestCookie:)
    public class func syncRequestCookie(_ request: NSMutableURLRequest) {
        guard let url = request.url else {
            return
        }

        let availableCookie = HTTPCookieStorage.shared.cookies(for: url) ?? []
        if !availableCookie.isEmpty {
            let reqHeader = HTTPCookie.requestHeaderFields(with: availableCookie)
            let cookieStr = reqHeader["Cookie"]
            request.setValue(cookieStr, forHTTPHeaderField: "Cookie")
        }
    }

    /// [EN] Saves the `Set-Cookie` headers of `response` in `HTTPCookieStorage.shared`, and returns the cookies.
    ///      URLSession saves them too, but later: the next request could miss them.
    /// [CN] 把 `response` 的 `Set-Cookie` 保存到 `HTTPCookieStorage.shared`，并返回这些 cookie。
    ///      URLSession 也会保存，但时机更晚：下一个请求可能拿不到。
    @discardableResult
    @objc(storeCookiesOfResponse:)
    public class func storeCookies(of response: HTTPURLResponse) -> [HTTPCookie] {
        guard let url = response.url else {
            return []
        }
        var headerFields = [String: String]()
        for (key, value) in response.allHeaderFields {
            if let key = key as? String, let value = value as? String {
                headerFields[key] = value
            }
        }
        let cookies = HTTPCookie.cookies(withResponseHeaderFields: headerFields, for: url)
        for cookie in cookies {
            HTTPCookieStorage.shared.setCookie(cookie)
        }
        return cookies
    }

    /// [EN] Syncs only the HttpOnly cookies of a request.
    /// [CN] 仅用于用于同步请求的 htp only cookie
    @objc(onlySyncRequestHttpOnlyCookie:)
    public class func onlySyncRequestHttpOnlyCookie(_ request: NSMutableURLRequest) {
        guard let url = request.url else {
            return
        }

        let availableCookie = HTTPCookieStorage.shared.cookies(for: url) ?? []
        if !availableCookie.isEmpty {
            // [EN] Joined with "; " and without a name that the header already holds (`a=1b=2;` corrupted both cookies).
            // [CN] 用 "; " 连接，且不重复添加请求头中已有的名称（`a=1b=2;` 会破坏两个 cookie）。
            var pairs = (request.value(forHTTPHeaderField: "Cookie") ?? "")
                .components(separatedBy: ";")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            let names = Set(pairs.map { $0.components(separatedBy: "=").first ?? "" })
            for cookie in availableCookie where cookie.isHTTPOnly && !names.contains(cookie.name) {
                pairs.append("\(cookie.name)=\(cookie.value)")
            }
            request.setValue(pairs.joined(separator: "; "), forHTTPHeaderField: "Cookie")
        }
    }

    /// [EN] The script that syncs the cookies of Ajax requests.
    /// [CN] 用于同步 ajax 请求的 cookie
    @objc(ajaxCookieScripts)
    public class func ajaxCookieScripts() -> String {
        var cookieStrings = [String]()
        for cookie in HTTPCookieStorage.shared.cookies ?? [] {
            // [EN] HttpOnly cookies are left out: a cookie written by `document.cookie` with the HttpOnly attribute is
            //      ignored entirely (RFC 6265, section 5.3, step 10); only WKHTTPCookieStore can set them.
            // [CN] 不包括 HttpOnly cookie：通过 `document.cookie` 写入并带 HttpOnly 属性的 cookie 会被整体忽略
            //      （RFC 6265 第 5.3 节第 10 步）；只能通过 WKHTTPCookieStore 设置。
            if cookie.isHTTPOnly {
                continue
            }
            var cookieString = "\(cookie.name)=\(cookie.value);"
            // [EN] `domain` and `path` are never nil in Swift, so both are always written (the Objective-C checks
            //      `cookie.domain || …` and `cookie.path || …` only skipped nil).
            // [CN] Swift 中 `domain` 与 `path` 不会为 nil，因此总是写入（Objective-C 的 `cookie.domain || …`、
            //      `cookie.path || …` 判断只跳过 nil）。
            cookieString += "domain=\(cookie.domain);"
            cookieString += "path=\(cookie.path);"
            if let expiresDate = cookie.expiresDate {
                cookieString += "expires=\(cookieDateFormatter().string(from: expiresDate));"
            }
            if cookie.isSecure {
                // [EN] Only https requests can carry this cookie.
                // [CN] 只有 https 请求才能携带该 cookie
                cookieString += "Secure;"
            }
            cookieStrings.append(cookieString)
        }
        // [EN] The strings go into the script as a JSON array, so no character of a name, value, domain or path can
        //      end the string literal (the Objective-C code skipped values with `'` and did not check names).
        // [CN] 这些字符串以 JSON 数组写入脚本，名称、值、domain 或 path 中的任何字符都无法结束字符串字面量
        //      （Objective-C 代码只跳过含 `'` 的值，没有检查名称）。
        guard !cookieStrings.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: cookieStrings, options: []),
              let json = String(data: data, encoding: .utf8) else {
            return ""
        }
        return "(function(){var c=\(json);for(var i=0;i<c.length;i++){document.cookie=c[i];}})();\n"
    }

    /// [EN] Syncs the cookies of a redirected request. Returns a mutable copy with the `Cookie` header set (a Swift
    /// [EN] `URLRequest` is a value, so the request passed in is not changed in place).
    /// [CN] 用于同步重定向请求的 cookie。返回设置了 `Cookie` 请求头的可变副本（Swift 的 `URLRequest` 是值类型，
    /// [CN] 因此不会原地修改传入的请求）。
    @objc(fixRequest:)
    public class func fixRequest(_ request: URLRequest) -> NSMutableURLRequest {
        // [EN] The copy of an NSURLRequest cannot fail in practice; if it did, the request is rebuilt from its parts
        //      instead of becoming a request to nothing.
        // [CN] NSURLRequest 的拷贝实际上不会失败；万一失败，用请求的各部分重建，而不是变成一个没有 URL 的请求。
        guard let fixedRequest = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
            let rebuilt = NSMutableURLRequest()
            rebuilt.url = request.url
            rebuilt.httpMethod = request.httpMethod ?? "GET"
            rebuilt.allHTTPHeaderFields = request.allHTTPHeaderFields
            rebuilt.httpBody = request.httpBody
            return rebuilt
        }

        var array: [String] = []
        let cookies = request.url.flatMap { HTTPCookieStorage.shared.cookies(for: $0) } ?? []
        for cookie in cookies {
            let value = "\(cookie.name)=\(cookie.value)"
            array.append(value)
        }

        let cookie = array.joined(separator: ";")
        fixedRequest.setValue(cookie, forHTTPHeaderField: "Cookie")
        return fixedRequest
    }

    @objc(copyNSHTTPCookieStorageToWKHTTPCookieStoreForWebViewOniOS11:withCompletion:)
    public class func copyNSHTTPCookieStorageToWKHTTPCookieStore(forWebViewOniOS11 webView: WKWebView, withCompletion completion: (() -> Void)?) {
        let cookies = HTTPCookieStorage.shared.cookies ?? []
        let cookieStroe = webView.configuration.websiteDataStore.httpCookieStore
        if cookies.isEmpty {
            completion?()
            return
        }
        // [EN] The completions of `setCookie` are not ordered, so a group calls `completion` after all of them. WebKit
        //      does not always call them (seen when the web view has no web content process yet, and reported for
        //      iOS 11+ in the notes): `completion` then runs after `cookieCopyTimeout`, once.
        // [CN] （补充）WebKit 并不总会回调（WebView 尚无 WebContent 进程时可见，笔记中也提到 iOS 11+ 的这一现象）：
        //      此时 `completion` 在 `cookieCopyTimeout` 之后执行，且只执行一次。
        // [CN] `setCookie` 的回调没有固定顺序，因此用 group 在全部完成后再调用 `completion`。
        let group = DispatchGroup()
        for cookie in cookies {
            group.enter()
            cookieStroe.setCookie(cookie) {
                group.leave()
            }
        }
        cylNotifyOnce(group, timeout: cookieCopyTimeout, completion: completion)
    }

    /// [EN] How long a copy between the two cookie stores waits for WebKit before its completion is called anyway, in
    /// [EN] seconds. Default 5.
    /// [CN] 两个 cookie 存储之间的复制等待 WebKit 的最长时间（秒），超时后仍会调用 completion。默认 5。
    @objc public static var cookieCopyTimeout: TimeInterval = 5

    /// [EN] Calls `completion` on the main queue when the group is done or after `timeout`, whichever is first; once.
    /// [CN] 在 group 完成或 `timeout` 到达时（以先到者为准）在主队列调用 `completion`；只调用一次。
    static func cylNotifyOnce(_ group: DispatchGroup, timeout: TimeInterval, completion: (() -> Void)?) {
        guard let completion = completion else {
            return
        }
        var called = false
        let call = {
            // [EN] Both paths run on the main queue, so the flag needs no lock. [CN] 两条路径都在主队列执行，标志无需加锁。
            if !called {
                called = true
                completion()
            }
        }
        group.notify(queue: .main, execute: call)
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: call)
    }

    /// [EN] When true, copying the web view's cookies to NSHTTPCookieStorage also removes the cookies of the page's URL
    /// [EN] that the web view no longer has, so a Set-Cookie that deletes a cookie in the WebContent process is mirrored
    /// [EN] in the app. Default false: with the Ajax hook on, cookies set by intercepted responses live only in
    /// [EN] NSHTTPCookieStorage and would be removed too.
    /// [CN] 为 true 时，把 WebView 的 cookie 同步到 NSHTTPCookieStorage 的同时，删除该页面 URL 下 WebView 已不存在的 cookie，
    /// [CN] 使 WebContent 进程中由 Set-Cookie 删除的 cookie 在 App 侧也被删除。默认 false：开启 Ajax hook 时，被拦截的响应设置的
    /// [CN] cookie 只存在于 NSHTTPCookieStorage，会被一并删除。
    @objc public static var removesCookiesMissingInWebView: Bool = false

    @objc(copyWKHTTPCookieStoreToNSHTTPCookieStorageForWebViewOniOS11:withCompletion:)
    public class func copyWKHTTPCookieStoreToNSHTTPCookieStorage(forWebViewOniOS11 webView: WKWebView, withCompletion completion: (() -> Void)?) {
        let cookieStroe = webView.configuration.websiteDataStore.httpCookieStore
        let pageURL = webView.url
        // [EN] `getAllCookies` does not always answer (see `cookieCopyTimeout`); the completion runs once either way.
        // [CN] `getAllCookies` 并不总会应答（见 `cookieCopyTimeout`）；无论如何 completion 都只执行一次。
        let group = DispatchGroup()
        group.enter()
        cylNotifyOnce(group, timeout: cookieCopyTimeout, completion: completion)
        cookieStroe.getAllCookies { cookies in
            defer { group.leave() }
            if CYLWebViewCookieManager.removesCookiesMissingInWebView, let pageURL = pageURL {
                let storage = HTTPCookieStorage.shared
                // [EN] The two stores may disagree on a leading dot of the domain.
                // [CN] 两个存储对 domain 开头的点可能不一致。
                func bareDomain(_ domain: String) -> String {
                    return domain.hasPrefix(".") ? String(domain.dropFirst()) : domain
                }
                for stored in storage.cookies(for: pageURL) ?? [] {
                    // [EN] HttpOnly cookies are kept: they are usually set natively and never reach the web view
                    //      through the document.cookie script, so missing there does not mean deleted.
                    // [CN] 保留 HttpOnly cookie：它们通常由原生代码设置，不会通过 document.cookie 脚本进入 WebView，
                    //      在那里不存在并不表示已被删除。
                    if stored.isHTTPOnly {
                        continue
                    }
                    var found = false
                    for cookie in cookies {
                        if cookie.name == stored.name && bareDomain(cookie.domain) == bareDomain(stored.domain) && cookie.path == stored.path {
                            found = true
                            break
                        }
                    }
                    if !found {
                        storage.deleteCookie(stored)
                    }
                }
            }
            // [EN] The cookies of the hosts on the cookie black list stay in the web view.
            // [CN] cookie 黑名单中主机的 cookie 留在 WebView 中。
            let excluded = CYLJSBridgeConfig.cookieHookExcludedPageRules
            for cookie in cookies where excluded.isEmpty || !CYLJSBridgeOriginRules.hostMatches(excluded, host: cookie.domain) {
                HTTPCookieStorage.shared.setCookie(cookie)
            }
        }
    }

    private static let formatter: DateFormatter = {
        // expires=Mon, 01 Aug 2050 06:44:35 GMT
        let formatter = DateFormatter()
        // [EN] A fixed locale: on a zh_CN device "EEE" / "MMM" would give "周一" / "8月" and the cookie date could not be parsed.
        // [CN] 固定 locale：在 zh_CN 设备上 "EEE" / "MMM" 会得到 "周一" / "8月"，cookie 的日期无法解析。
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(abbreviation: "UTC")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter
    }()

    @objc(cookieDateFormatter)
    public class func cookieDateFormatter() -> DateFormatter {
        return formatter
    }
}
